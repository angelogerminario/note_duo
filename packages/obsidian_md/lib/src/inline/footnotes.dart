import '../blocks/source_block.dart';
import '../edit/table_text.dart';
import 'inline_node.dart';
import 'inline_parser.dart';
import 'link_refs.dart';

/// A footnote as the note's reader meets it.
final class Footnote {
  const Footnote(this.number, this.text, {this.label});

  /// Its place among the note's footnotes, from 1, in the order of their first marks.
  final int number;

  /// Its Markdown: the definition's (with the indented lines that go on with it), or what
  /// `^[…]` holds. Null for a mark whose definition isn't in the note.
  final String? text;

  /// `[^label]`'s label; null for an inline one.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is Footnote && other.number == number && other.text == text && other.label == label;

  @override
  int get hashCode => Object.hash(number, text, label);
}

/// A mark in a block: `[^label]`, or (no label) `^[text]` starting at `at` in its source.
typedef _Mark = ({String? label, int at, String text});

/// A note's footnotes, numbered as Obsidian's reading view does: `[^label]` and `^[text]` alike in
/// the order they are first met (a label used twice keeps its number); a definition nothing
/// points at comes after them.
final class Footnotes {
  Footnotes._(this._byLabel, this._inline);

  /// A note without footnotes.
  static final none = Footnotes._(const {}, const {});

  factory Footnotes.of(List<SourceBlock> blocks, [LinkRefs? refs]) {
    final texts = <String, String>{};
    for (final (i, b) in blocks.indexed) {
      if (b.kind == BlockKind.footnote) texts.putIfAbsent(_key(b.label!), () => _textAt(blocks, i));
    }
    final byLabel = <String, Footnote>{};
    final inline = Map<SourceBlock, Map<int, Footnote>>.identity();
    var number = 0;
    for (final b in blocks) {
      if (!_mayHaveMarks(b)) continue;
      for (final mark in _marksIn(b, refs ?? LinkRefs.none)) {
        if (mark.label case final label?) {
          final key = _key(label);
          byLabel[key] ??= Footnote(++number, texts[key], label: label);
        } else {
          (inline[b] ??= {})[mark.at] = Footnote(++number, mark.text);
        }
      }
    }
    for (final b in blocks) {
      if (b.kind != BlockKind.footnote) continue;
      final key = _key(b.label!);
      byLabel[key] ??= Footnote(++number, texts[key], label: b.label);
    }
    return number == 0 ? none : Footnotes._(byLabel, inline);
  }

  final Map<String, Footnote> _byLabel;
  final Map<SourceBlock, Map<int, Footnote>> _inline;

  /// The footnote of `[^label]`.
  Footnote? operator [](String label) => _byLabel[_key(label)];

  /// The footnote of [node], a mark in [block] (one of the note's, by identity); [shift]: where
  /// the text [node] was read from starts in the block's source.
  Footnote? of(SourceBlock block, InlineNode node, int shift) => switch (node.name) {
    final label? => this[label],
    null => _inline[block]?[node.range.start + shift],
  };

  /// Whether [block] shows the same footnotes with these as [same], its equal in another version of
  /// the note, does with [others].
  bool readsAs(SourceBlock block, Footnotes others, SourceBlock same) {
    if (identical(this, others) && identical(block, same)) return true;
    if (block.kind == BlockKind.footnote && this[block.label!] != others[block.label!]) return false;
    if (!_mayHaveMarks(block)) return true;
    return _same(_byLabel, others._byLabel) &&
        _same(_inline[block] ?? const {}, others._inline[same] ?? const {});
  }

  static bool _same<K>(Map<K, Footnote> a, Map<K, Footnote> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  static bool _mayHaveMarks(SourceBlock b) => b.source.contains('[^') || b.source.contains('^[');

  /// The marks found in a block (its text never changes): an edit elsewhere only numbers them again.
  /// They go with their block.
  static final _found = Expando<({LinkRefs refs, List<_Mark> marks})>('footnote marks');

  static List<_Mark> _marksIn(SourceBlock b, LinkRefs refs) {
    final known = _found[b];
    if (known != null && refs.sameLabels(known.refs)) return known.marks;
    final marks = <_Mark>[];
    void meet(List<InlineNode> nodes, int at, String text) {
      for (final n in nodes.expand((n) => n.walk)) {
        if (n.kind != InlineKind.footnoteRef) continue;
        marks.add((label: n.name, at: at + n.range.start, text: n.content?.of(text) ?? ''));
      }
    }

    if (b.kind == BlockKind.table) {
      for (final c in TableText.of(b)?.cells ?? const <PipeTableCell>[]) {
        final text = c.text.of(b.source);
        meet(parseInline(text, 0, null, false, refs), c.text.start, text);
      }
    } else if (!b.kind.isWhole && b.kind != BlockKind.rule) {
      meet(parseInline(b.source, b.prefixLength, b.contentEnd, false, refs), 0, b.source);
    }
    _found[b] = (refs: refs, marks: marks);
    return marks;
  }

  static String _key(String label) => label.toLowerCase();

  /// The definition at [i] and the indented lines going on with it, their indent gone.
  static String _textAt(List<SourceBlock> blocks, int i) {
    final out = StringBuffer(blocks[i].content);
    var blanks = 0;
    for (final b in blocks.skip(i + 1)) {
      if (b.kind == BlockKind.blank) {
        blanks++;
        continue;
      }
      final String text;
      if (b.kind == BlockKind.paragraph && b.indent >= 2) {
        text = b.content;
      } else if (b.kind == BlockKind.code && b.outerIndent == 0 && !b.isFenced) {
        text = [for (final r in b.codeLines()) r.of(b.source)].join('\n'); // after a blank line
      } else {
        break;
      }
      out.write('${'\n' * (blanks + 1)}$text');
      blanks = 0;
    }
    return out.toString();
  }
}
