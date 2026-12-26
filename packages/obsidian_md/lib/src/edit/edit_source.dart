import '../blocks/source_block.dart';
import '../blocks/split.dart';
import '../chars.dart';
import '../inline/inline_node.dart';
import '../inline/inline_parser.dart';
import '../source_range.dart';

/// Read-only view of the text a command runs on: lines (split at `\n`, the `\r` of CRLF part
/// of the line ending, as the splitter does), the editor's blocks and their inline nodes.
final class EditSource {
  /// [blocks], when given, are [text]'s blocks as `splitBlocks` makes them (the editor keeps
  /// them): no split of the whole text.
  EditSource(this.text, {List<SourceBlock>? blocks}) : _blocks = blocks {
    var start = 0;
    while (true) {
      final nl = text.indexOf('\n', start);
      if (nl < 0) {
        _starts.add(start);
        _ends.add(text.length);
        break;
      }
      _starts.add(start);
      _ends.add(nl > start && text.codeUnitAt(nl - 1) == cr ? nl - 1 : nl);
      start = nl + 1;
    }
  }

  final String text;
  final _starts = <int>[], _ends = <int>[];

  int get length => text.length;
  int get lineCount => _starts.length;

  /// The line holding [offset] (clamped into the text).
  int line(int offset) {
    final o = offset.clamp(0, length);
    var lo = 0, hi = _starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= o) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// Line [i] without its line ending.
  SourceRange lineRange(int i) => SourceRange(_starts[i], _ends[i]);
  String lineText(int i) => text.substring(_starts[i], _ends[i]);

  /// The line ending after line [i] (empty on the last line).
  String newlineAfter(int i) => text.substring(_ends[i], i + 1 < _starts.length ? _starts[i + 1] : _ends[i]);

  bool isBlank(int i) => lineText(i).trim().isEmpty;

  /// Lines a selection touches. A non-empty selection ending at the start of a line doesn't
  /// include that line.
  (int, int) lineSpan(SourceRange sel) {
    final first = line(sel.start);
    var last = line(sel.end);
    if (sel.length > 0 && last > first && _starts[last] == sel.end) last--;
    return (first, last);
  }

  /// Lines `first…last` as one range, without the final line ending.
  SourceRange lines(int first, int last) => SourceRange(_starts[first], _ends[last]);

  String str(SourceRange r) => text.substring(r.start.clamp(0, length), r.end.clamp(0, length));

  int? unit(int i) => i >= 0 && i < length ? text.codeUnitAt(i) : null;
  String? charAt(int i) => i >= 0 && i < length ? text[i] : null;

  // Blocks.

  final List<SourceBlock>? _blocks;
  late final List<SourceBlock> blocks = _blocks ?? splitBlocks(text);

  /// First line of each block.
  late final List<int> blockLines = () {
    final out = <int>[];
    var l = 0;
    for (final b in blocks) {
      out.add(l);
      l += '\n'.allMatches(b.source).length;
    }
    return out;
  }();

  /// Index of the block holding line [l].
  int blockAtLine(int l) {
    var lo = 0, hi = blockLines.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (blockLines[mid] <= l) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  SourceBlock blockOfLine(int l) => blocks[blockAtLine(l)];
  SourceBlock blockAt(int offset) => blockOfLine(line(offset));

  /// Lines of block [b], first to last.
  (int, int) blockLineSpan(int b) {
    final first = blockLines[b];
    final source = blocks[b].source;
    final newlines = '\n'.allMatches(source).length;
    final endsWithNewline = source.endsWith('\n');
    return (first, first + newlines - (endsWithNewline ? 1 : 0));
  }

  /// A fenced code or math block holding [offset], as `(first line, last line, closed)`.
  (int, int, bool)? fenceAt(int offset) {
    final b = blockAtLine(line(offset));
    final block = blocks[b];
    final fenced = (block.kind == BlockKind.code && block.isFenced) || block.kind == BlockKind.math;
    if (!fenced) return null;
    final (first, last) = blockLineSpan(b);
    return (first, last, block.kind == BlockKind.math || block.closed);
  }

  bool isVerbatim(int offset) => blockAt(offset).isVerbatim;

  /// Inline nodes (all depths) of the line [l], when it's a line block.
  List<InlineNode> inlinesOfLine(int l) {
    final b = blockAtLine(l);
    final block = blocks[b];
    if (block.kind.isWhole) return const [];
    final start = _starts[blockLines[b]];
    final nodes = parseInline(
      text,
      start + block.prefixLength,
      start + block.contentEnd,
      block.kind != BlockKind.heading,
    );
    return [for (final n in nodes) ...n.walk];
  }

  /// Whether [offset] is inside code, math, a comment or frontmatter (no autocomplete there).
  bool inLiteral(int offset) {
    final block = blockAt(offset);
    if (const {
      BlockKind.code,
      BlockKind.math,
      BlockKind.frontmatter,
      BlockKind.comment,
    }.contains(block.kind)) {
      return true;
    }
    return inlinesOfLine(line(offset)).any(
      (n) =>
          const {InlineKind.code, InlineKind.math, InlineKind.comment}.contains(n.kind) &&
          n.range.start < offset &&
          offset < n.range.end,
    );
  }
}
