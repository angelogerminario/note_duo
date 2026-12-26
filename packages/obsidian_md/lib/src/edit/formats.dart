import '../inline/inline_node.dart';
import '../source_range.dart';
import 'edit_command.dart';
import 'edit_source.dart';
import 'inline_commands.dart';
import 'line_prefix.dart';
import 'turn_into.dart';

/// What the selection already is, for a toolbar's lit buttons. Each is lit exactly when its
/// command would take that formatting away: `ToggleInline` unwraps, `TurnInto` turns the
/// lines back into text, the quote button unquotes, `InsertLink` unlinks.
final class ActiveFormats {
  const ActiveFormats({this.inline = const {}, this.block, this.quoted = false, this.link = false, this.verbatim = false});

  static const none = ActiveFormats();

  /// The inline styles around the selection: a caret strictly inside one, or between the
  /// empty pair a toggle just typed (`**‸**`).
  final Set<InlineStyle> inline;

  /// The type every non-blank line of the selection has (a blank line is text): a
  /// paragraph, a heading, a bulleted, numbered or task list. Null where they differ and in
  /// a fenced block.
  final BlockType? block;

  /// In a quote or a callout.
  final bool quoted;

  /// Inside a Markdown link, `[label](url)`.
  final bool link;

  /// In a fenced code or math block, or the frontmatter: nothing to format, no line to turn into another kind.
  final bool verbatim;

  bool has(InlineStyle style) => inline.contains(style);

  @override
  bool operator ==(Object other) =>
      other is ActiveFormats &&
      other.block == block &&
      other.quoted == quoted &&
      other.link == link &&
      other.verbatim == verbatim &&
      other.inline.length == inline.length &&
      other.inline.containsAll(inline);

  @override
  int get hashCode => Object.hash(block, quoted, link, verbatim, Object.hashAllUnordered(inline));

  @override
  String toString() =>
      'ActiveFormats(${[...inline.map((s) => s.name), ?block?.kind.name, if (quoted) 'quoted', if (link) 'link', if (verbatim) 'verbatim'].join(', ')})';
}

ActiveFormats formatsAt(EditSource src, SourceRange sel) {
  if (src.isVerbatim(sel.start)) return const ActiveFormats(verbatim: true);
  final inline = {
    for (final s in InlineStyle.values)
      if (emptyPairAt(src.text, sel, s) != null || enclosingInline(src, sel, (k) => k == s.kind) != null) s,
  };
  final (first, last) = src.lineSpan(sel);
  BlockType? block;
  for (var l = first; l <= last; l++) {
    if (src.isBlank(l)) continue;
    final type = lineTypeOf(LinePrefix.parse(src.lineText(l))) ?? BlockType.paragraph;
    if (block != null && block != type) {
      block = null;
      break;
    }
    block = type;
  }
  final blank = [for (var l = first; l <= last; l++) l].every(src.isBlank);
  return ActiveFormats(
    inline: inline,
    block: blank ? BlockType.paragraph : block,
    quoted: quoteRun(src, src.line(sel.start)) != null,
    link: enclosingInline(src, sel, (k) => k == InlineKind.link) != null,
  );
}
