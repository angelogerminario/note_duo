import '../chars.dart';
import '../source_range.dart';
import 'quote.dart';

/// Kinds of editor blocks (internal EDITOR §1).
///
/// Text constructs are **one block per line** (paragraph lines, headings, list items, tasks,
/// quote lines, footnote definitions), because Obsidian notes are written line by line and
/// Return inserts a single newline. Constructs that only make sense whole are one block each:
/// frontmatter, code, math, comments, tables and HTML blocks.
enum BlockKind {
  /// A line with only whitespace (also the empty last line after a final newline).
  blank,
  paragraph,
  heading,
  bullet,
  ordered,
  task,

  /// A `>` line that is not a list item or a callout header. Callout bodies included.
  quote,

  /// `> [!type]± Title`.
  calloutHeader,

  /// `---`, `***`, `___`: always a divider, even under text.
  rule,
  frontmatter,

  /// Fenced code (```` ``` ```` or `~~~`). An unclosed fence is a one-line block
  /// ([SourceBlock.closed] is false) instead of swallowing the rest of the note. Also
  /// indented code (4 columns, after a blank line, outside lists): see [SourceBlock.isFenced].
  code,

  /// `$$ … $$`.
  math,
  table,

  /// `%% … %%` on lines of their own.
  comment,

  /// Lines from a block-level HTML tag (`<details>`, `<div>`, `<!--`…) to the next blank line.
  html,

  /// `[^label]: text`. Its prefix is `[^label]: `; continuation lines are separate blocks.
  footnote;

  /// Whether the block is edited as one raw multi-line field.
  bool get isWhole => switch (this) {
    frontmatter || code || math || table || comment || html => true,
    _ => false,
  };
}

/// One block of a note: an exact slice of its source.
///
/// `source` = [prefix] + [content] + [lineEnding]. The prefix is the leading syntax the editor
/// draws as widgets (indent, `> `, `- [ ] `, `## `); whole blocks have no prefix. A whole
/// block inside a quote or callout (code, math, a table) has [quoteLevel] > 0 and every line
/// starts with its quote markers: [innerLines] gives the lines without them.
final class SourceBlock {
  const SourceBlock({
    required this.kind,
    required this.source,
    required this.contentEnd,
    this.prefixLength = 0,
    this.quoteLevel = 0,
    this.outerIndent = 0,
    this.indent = 0,
    this.headingLevel = 0,
    this.marker,
    this.taskState,
    this.language,
    this.calloutType,
    this.label,
    this.closed = true,
  });

  final BlockKind kind;

  /// Exact text of the block, including its line ending (none on the last line of a note).
  final String source;

  /// Length of the leading syntax ([prefix]).
  final int prefixLength;

  /// Offset in [source] where the line ending starts.
  final int contentEnd;

  /// Number of `>` levels.
  final int quoteLevel;

  /// For a quote or a whole block (code, a table…) inside a list item (`- a⏎  > b`), the
  /// item's text column ([itemColumn]); 0 for other blocks. Drawn as space before the block.
  final int outerIndent;

  /// Columns of whitespace before a list marker or paragraph text (tab = 4), inside quotes.
  final int indent;

  final int headingLevel;

  /// List marker as written: `-`, `*`, `+`, `1.`, `3)`.
  final String? marker;

  /// The character between the task brackets: ` `, `x`, `/`, `-`, `>`, `?`…
  final String? taskState;

  /// First word of a code fence's info string.
  final String? language;

  /// Callout type (lower case) of a callout header and of its body lines.
  final String? calloutType;

  /// Footnote label of a [BlockKind.footnote] (`1` for `[^1]: `).
  final String? label;

  /// False for a code fence without a closing fence.
  final bool closed;

  /// The column a list item's text starts at, after its quote markers (CommonMark §5.2): its
  /// [indent], its [marker] and the 1–4 columns of space after it (1 when there are more, or
  /// none). A line indented this far belongs to the item; an item indented less is a sibling
  /// (or a parent's). Other blocks: their [indent].
  int get itemColumn {
    final m = marker;
    if (m == null) return indent;
    final after = quoteLevel == 0 ? 0 : quotePrefixEnd(source, 0, contentEnd, quoteLevel);
    var i = skipSpaces(source, after < 0 ? 0 : after, contentEnd) + m.length;
    final start = indent + m.length;
    var column = start;
    while (i < contentEnd && isSpaceOrTab(source.codeUnitAt(i))) {
      column = source.codeUnitAt(i) == tab ? (column ~/ 4 + 1) * 4 : column + 1;
      i++;
    }
    return column == start || column - start > 4 ? start + 1 : column;
  }

  /// Whether it takes no formatting, its text being no Markdown: fenced code, math, frontmatter.
  bool get isVerbatim => switch (kind) {
    BlockKind.math || BlockKind.frontmatter => true,
    BlockKind.code => isFenced,
    _ => false,
  };

  /// Whether a [BlockKind.code] block has fences (false: indented code).
  bool get isFenced {
    final lines = innerLines();
    if (lines.isEmpty) return false;
    final first = lines.first.of(source).trimLeft();
    return first.startsWith('```') || first.startsWith('~~~');
  }

  /// Each line of the block without its line ending and its [quoteLevel] quote markers, as
  /// ranges of [source].
  List<SourceRange> innerLines() {
    final out = <SourceRange>[];
    var start = 0;
    while (true) {
      var nl = source.indexOf('\n', start);
      final next = nl < 0 ? source.length : nl + 1;
      if (nl < 0) nl = source.length;
      final end = nl > start && source.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
      var from = start;
      if (quoteLevel > 0) {
        final after = quotePrefixEnd(source, start, end, quoteLevel);
        from = after < 0 ? start : after;
      }
      out.add(SourceRange(from, end));
      if (next >= source.length) break;
      start = next;
    }
    return out;
  }

  /// The block's lines without quote markers, joined with `\n`.
  String get innerText => [for (final r in innerLines()) r.of(source)].join('\n');

  /// The code a [BlockKind.code] block shows, line by line (CommonMark §4.4–4.5): between its
  /// fences, each line past as much of the opening fence's indent as it has; an indented block's
  /// lines past their first 4 columns (after the list item's text it is in). Ranges of [source];
  /// empty when nothing is between the fences.
  List<SourceRange> codeLines() {
    final lines = innerLines();
    if (!isFenced) return [for (final l in lines) _pastColumns(l, outerIndent + 4)];
    final open = lines.first;
    final indent = columnsOf(source.substring(open.start, skipSpaces(source, open.start, open.end)));
    final last = closed && lines.length > 1 ? lines.length - 1 : lines.length;
    return [for (final l in lines.sublist(1, last)) _pastColumns(l, indent)];
  }

  /// [line] past up to [columns] columns of its indent (a tab that would go past them stays).
  SourceRange _pastColumns(SourceRange line, int columns) {
    var i = line.start, at = 0;
    while (i < line.end && at < columns) {
      final c = source.codeUnitAt(i);
      final next = c == space ? at + 1 : (c == tab ? (at ~/ 4 + 1) * 4 : -1);
      if (next < 0 || next > columns) break;
      at = next;
      i++;
    }
    return SourceRange(i, line.end);
  }

  String get prefix => source.substring(0, prefixLength);
  String get content => source.substring(prefixLength, contentEnd);
  String get lineEnding => source.substring(contentEnd);

  @override
  bool operator ==(Object other) =>
      other is SourceBlock &&
      other.kind == kind &&
      other.source == source &&
      other.prefixLength == prefixLength &&
      other.contentEnd == contentEnd &&
      other.quoteLevel == quoteLevel &&
      other.outerIndent == outerIndent &&
      other.indent == indent &&
      other.headingLevel == headingLevel &&
      other.marker == marker &&
      other.taskState == taskState &&
      other.language == language &&
      other.calloutType == calloutType &&
      other.label == label &&
      other.closed == closed;

  @override
  int get hashCode => Object.hash(
    kind,
    source,
    prefixLength,
    contentEnd,
    quoteLevel,
    outerIndent,
    indent,
    headingLevel,
    marker,
    taskState,
    language,
    calloutType,
    label,
    closed,
  );

  @override
  String toString() {
    final facts = [
      if (quoteLevel > 0) 'q$quoteLevel',
      if (outerIndent > 0) 'in item at $outerIndent',
      if (indent > 0) 'indent $indent',
      if (headingLevel > 0) 'h$headingLevel',
      if (marker != null) 'marker $marker',
      if (taskState != null) 'task "$taskState"',
      if (language != null) 'lang $language',
      if (calloutType != null) 'callout $calloutType',
      if (label != null) 'label $label',
      if (!closed) 'unclosed',
    ];
    final escaped = source.replaceAll('\r', r'\r').replaceAll('\n', r'\n');
    return '${kind.name}(${[...facts, 'prefix $prefixLength'].join(', ')}): "$escaped"';
  }
}
