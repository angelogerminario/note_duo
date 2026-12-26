import 'package:obsidian_md/obsidian_md.dart';

import '../../workspace/page_find.dart';
import 'doc_link_refs.dart';
import 'editor_doc.dart';

/// Where [query] is in the note [doc], its properties left out: what the editor paints and counts
/// and what Replace changes, in the same order. A match in an address the note doesn't show (a
/// link's, a picture's) is no match, so Replace All never breaks a link; in source mode, where the
/// addresses are on the page, it is one.
List<(int, int)> findInNote(EditorDoc doc, String query) {
  final blocks = doc.blocks;
  final properties = blocks.isNotEmpty && blocks.first.kind == BlockKind.frontmatter;
  final all = findAll(doc.text, query, from: properties ? blocks.first.end : 0);
  if (!doc.gridTables || all.isEmpty) return all;
  final seen = <(int, int)>[];
  EditorBlock? at;
  var hidden = const <_Hidden>[];
  for (final m in all) {
    if (at == null || m.$1 >= at.end) {
      at = doc.blockAt(m.$1);
      hidden = _hiddenIn(doc, at);
    }
    if (!hidden.any((h) => h.takes(m))) seen.add(m);
  }
  return seen;
}

/// An address the note doesn't show, and the link it is part of (note offsets).
final class _Hidden {
  const _Hidden(this.from, this.to, this.link);

  final int from, to;
  final SourceRange link;

  /// Whether [m] reaches into the address; not when it is the whole link, which goes as one.
  bool takes((int, int) m) => m.$1 < to && m.$2 > from && !(m.$1 <= link.start && m.$2 >= link.end);
}

List<_Hidden> _hiddenIn(EditorDoc doc, EditorBlock b) {
  final refs = doc.linkRefs;
  // `[label]: address`: metadata, and its label has to stay the one its links name.
  if (refs.defines(b.block)) return [_Hidden(b.start, b.end, SourceRange(b.start, b.end))];
  final texts = switch (doc.tableOf(b)) {
    final table? => [for (final c in table.cells) (b.start + c.text.start, b.start + c.text.end)],
    null when b.kind.isWhole => const <(int, int)>[],
    null => [(b.start + b.block.prefixLength, b.contentEnd)],
  };
  return [
    for (final (start, end) in texts)
      for (final top in parseInline(doc.text, start, end, false, refs))
        for (final n in top.walk) ?_address(n),
  ];
}

_Hidden? _address(InlineNode n) => switch (n.kind) {
  // `[label]` and `[label][]`: the words are the label that finds the address.
  InlineKind.link when n.name != null && n.markers.last.length <= 3 => _Hidden(
    n.range.start,
    n.range.end,
    n.range,
  ),
  InlineKind.link => _Hidden(n.markers.last.start, n.markers.last.end, n.range),
  // `[[Note|words]]`: the note's name; without words of its own the name is what shows.
  InlineKind.wikiLink when n.markers.first.length > 2 => _Hidden(
    n.markers.first.start + 2,
    n.markers.first.end,
    n.range,
  ),
  InlineKind.image || InlineKind.embed || InlineKind.html => _Hidden(n.range.start, n.range.end, n.range),
  _ => null,
};
