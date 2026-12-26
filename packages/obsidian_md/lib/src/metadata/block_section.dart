import '../blocks/source_block.dart';
import '../blocks/split.dart';

/// The block a `^id` names (`![[Note#^id]]`), without the marker and surrounding newlines:
/// the paragraph or list item it ends (an item with its nested items), or, when it stands on a
/// line of its own, the block above it (a whole quote, callout, list, table or code block).
/// Null when no block has that id.
String? blockSection(String text, String id) {
  final marker = RegExp('(?:^|[ \\t])\\^${RegExp.escape(id)}[ \\t]*\$');
  final blocks = splitBlocks(text);
  final i = blocks.indexWhere((b) => b.kind != BlockKind.blank && marker.hasMatch(b.source.trimRight()));
  if (i < 0) return null;
  final own = blocks[i].source.trimRight().replaceFirst(marker, '');
  int first, last;
  String tail;
  if (own.trim().isEmpty) {
    last = i - 1;
    while (last >= 0 && blocks[last].kind == BlockKind.blank) {
      last--;
    }
    if (last < 0) return null;
    first = last;
    final group = _group(blocks[last].kind);
    while (group != null && first > 0 && _group(blocks[first - 1].kind) == group) {
      first--;
    }
    tail = blocks[last].source;
  } else {
    first = i;
    last = i;
    tail = own;
    final group = _group(blocks[i].kind);
    if (group == _Group.paragraph) {
      while (first > 0 && blocks[first - 1].kind == BlockKind.paragraph) {
        first--;
      }
    } else if (group == _Group.list) {
      final indent = _indent(blocks[i].source);
      final children = blocks
          .skip(i + 1)
          .takeWhile((b) => b.kind != BlockKind.blank && _indent(b.source) > indent);
      if (children.isNotEmpty) tail = '$own\n${children.map((b) => b.source).join()}';
      last = i;
    }
  }
  final head = blocks.sublist(first, last).map((b) => b.source).join();
  return '$head$tail'.replaceFirst(RegExp(r'^[\r\n]+'), '').replaceFirst(RegExp(r'[\r\n]+$'), '');
}

enum _Group { paragraph, list, quote }

_Group? _group(BlockKind kind) => switch (kind) {
  BlockKind.paragraph => _Group.paragraph,
  BlockKind.bullet || BlockKind.ordered || BlockKind.task => _Group.list,
  BlockKind.quote || BlockKind.calloutHeader => _Group.quote,
  _ => null,
};

int _indent(String line) => line.length - line.trimLeft().length;
