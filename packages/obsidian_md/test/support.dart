import 'dart:io';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Inline nodes of one line, as parsed by the editor and the index.
List<InlineNode> inl(String s, {bool blockId = false}) => parseInline(s, 0, s.length, blockId);

Iterable<InlineNode> walkAll(List<InlineNode> nodes) => nodes.expand((n) => n.walk);

List<InlineNode> all(List<InlineNode> nodes, InlineKind kind) => [
  for (final n in walkAll(nodes))
    if (n.kind == kind) n,
];

String str(String s, SourceRange? r) => r == null ? '<null>' : r.of(s);

List<String> markerTexts(String s, InlineNode n) => [for (final m in n.markers) m.of(s)];

/// Structural invariants: ranges in bounds, children inside their parent and in order,
/// content and markers inside the node, markers sorted; top-level nodes cover the range in
/// order (with a gap only before a trailing block id).
void checkInvariants(String s, List<InlineNode> nodes, int start, int end, [String label = '']) {
  final failures = <String>[];
  void check(InlineNode n, SourceRange parent) {
    if (!parent.covers(n.range)) failures.add('${n.kind.name} ${n.range} outside $parent');
    final c = n.content;
    if (c != null && !n.range.covers(c)) failures.add('${n.kind.name} content $c outside');
    var last = n.range.start;
    for (final m in n.markers) {
      if (m.start < last || m.end > n.range.end) failures.add('${n.kind.name} marker $m misplaced');
      last = m.end;
    }
    var lastChild = n.range.start;
    for (final child in n.children) {
      if (child.range.start < lastChild) failures.add('${child.kind.name} overlaps a sibling');
      lastChild = child.range.end;
      check(child, n.range);
    }
  }

  var at = start;
  for (final n in nodes) {
    if (n.range.start != at && n.kind != InlineKind.blockId) {
      failures.add('gap or overlap at $at before ${n.kind.name} ${n.range}');
    }
    at = n.range.end;
    check(n, SourceRange(start, end));
  }
  if (nodes.isNotEmpty && nodes.last.kind != InlineKind.blockId && at != end) {
    failures.add('nodes end at $at, not $end');
  }
  expect(failures, isEmpty, reason: '$label ${failures.take(5)}');
}

/// Splits [text], checks the round trip, parses every line block's inlines and checks their
/// invariants, then extracts metadata (returned).
NoteMetadata checkNote(String text, String label) {
  final blocks = splitBlocks(text);
  expect(blocks.map((b) => b.source).join(), text, reason: '$label round trip');
  var offset = 0;
  for (final b in blocks) {
    if (!b.kind.isWhole) {
      final start = offset + b.prefixLength, end = offset + b.contentEnd;
      final nodes = parseInline(text, start, end, b.kind != BlockKind.heading);
      checkInvariants(text, nodes, start, end, label);
    }
    if (b.kind == BlockKind.table) {
      final t = parseTable(b);
      expect(t, isNotNull, reason: '$label table');
      for (final row in [t!.header, ...t.rows]) {
        for (final c in row.cells) {
          checkInvariants(b.source, parseInline(b.source, c.start, c.end), c.start, c.end, label);
        }
      }
    }
    offset += b.source.length;
  }
  return extractMetadata(text, blocks);
}
