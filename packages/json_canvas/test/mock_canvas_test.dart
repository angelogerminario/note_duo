// Canvases on generated files (mock files only): written the way Obsidian writes them — tabs,
// one node per line, its key order, keys this app doesn't know — by an independent writer
// (dart:convert per node), read and written back byte for byte; an edit to one card leaves
// every other line as it was.
import 'dart:convert';
import 'dart:math';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

const _texts = [
  '# Plan\n\n- [ ] ship\n- [x] fold',
  'Quotes "inside", a \\ backslash and a tab\there',
  'ünïcode, 東京, مرحبا, 👩‍💻 and 🇯🇵',
  '',
  'Line one\r\nWindows line two',
  'Control \u0001 and \u001f characters',
  r'Math $x^2$ and `code` with [[Link]]',
];

/// One canvas as Obsidian lays it out.
String obsidianCanvas(Random r) {
  // JSON Canvas positions and sizes are integers (Obsidian writes them so; the codec rounds).
  int coord() => r.nextInt(8000) - 4000;
  String hexId() => [for (var i = 0; i < 16; i++) r.nextInt(16).toRadixString(16)].join();
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  final ids = <String>[];
  Map<String, Object?> node() {
    final id = hexId();
    ids.add(id);
    final kind = r.nextInt(6);
    final frame = {'x': coord(), 'y': coord(), 'width': 50 + r.nextInt(600), 'height': 50 + r.nextInt(400)};
    final m = <String, Object?>{'id': id};
    switch (kind) {
      case 0 || 1:
        m
          ..['type'] = 'text'
          ..['text'] = pick(_texts)
          ..addAll(frame);
      case 2:
        m
          ..['type'] = 'file'
          ..['file'] = pick(['Projects/Duo.md', 'Attachments/Scan 1.pdf', 'Café/東京.png'])
          ..addAll({if (r.nextBool()) 'subpath': pick(['#Goals', '#^abc123'])})
          ..addAll(frame);
      case 3:
        m
          ..['type'] = 'link'
          ..['url'] = 'https://example.com/${r.nextInt(99)}?q=a&b=%20'
          ..addAll(frame);
      case 4:
        m
          ..['type'] = 'group'
          ..addAll(frame)
          ..addAll({
            if (r.nextBool()) 'label': pick(['Plan', 'Ideas 💡', '']),
            if (r.nextInt(4) == 0) ...{'background': 'Attachments/bg.png', 'backgroundStyle': pick(['cover', 'ratio', 'repeat'])},
          });
      default:
        m
          ..['type'] = pick(['hologram', 'plugin-widget'])
          ..addAll(frame)
          ..['pluginData'] = {'depth': r.nextInt(9), 'tags': ['a', 'b'], 'nested': {'ok': true, 'none': null}};
    }
    if (r.nextInt(3) == 0) m['color'] = pick(['1', '2', '3', '4', '5', '6', '#ff8800', '#00AAFF']);
    if (r.nextInt(5) == 0) m['styleAttributes'] = r.nextBool() ? <String, Object?>{} : {'shape': 'pill', 'border': 'dashed'};
    return m;
  }

  final nodes = [for (var i = 0; i < 1 + r.nextInt(40); i++) node()];
  final edges = [
    for (var i = 0; i < (ids.length < 2 ? 0 : r.nextInt(ids.length * 2)); i++)
      {
        'id': hexId(),
        'fromNode': pick(ids),
        if (r.nextBool()) 'fromSide': pick(['top', 'right', 'bottom', 'left']),
        if (r.nextInt(4) == 0) 'fromEnd': pick(['none', 'arrow']),
        'toNode': pick(ids),
        if (r.nextBool()) 'toSide': pick(['top', 'right', 'bottom', 'left']),
        if (r.nextInt(4) == 0) 'toEnd': pick(['none', 'arrow']),
        if (r.nextInt(3) == 0) 'color': pick(['1', '4', '#123456']),
        if (r.nextInt(3) == 0) 'label': pick(['leads to', 'blocks "x"', '→ 次']),
      },
  ];
  String list(List<Map<String, Object?>> items) =>
      items.isEmpty ? '[]' : '[\n${items.map((n) => '\t\t${jsonEncode(n)}').join(',\n')}\n\t]';
  final metadata = r.nextInt(3) == 0;
  return [
    '{',
    '\t"nodes":${list(nodes)},',
    '\t"edges":${list(edges)}${metadata ? ',' : ''}',
    if (metadata) '\t"metadata":{"version":"1.0-1.0","frontmatter":{}}',
    '}',
  ].join('\n');
}

void main() {
  final r = Random(2026);
  final canvases = [for (var i = 0; i < 60; i++) obsidianCanvas(r)];

  test('Obsidian-written canvases come back byte for byte', () {
    for (final (i, text) in canvases.indexed) {
      final doc = CanvasDoc.decode(text);
      expect(doc.encode(), text, reason: 'canvas $i');
      expect(doc.nodes.length, '\t\t{"id"'.allMatches(text).length - doc.edges.length, reason: 'canvas $i');
    }
  });

  test('moving one card rewrites only its line', () {
    for (final (i, text) in canvases.indexed) {
      final doc = CanvasDoc.decode(text);
      // Not a group: moving one moves the cards inside it too.
      final moved = doc.nodes.where((n) => n.content is! GroupContent).firstOrNull;
      if (moved == null) continue;
      final after = doc.move({moved.id}, 20, -20).encode().split('\n');
      final before = text.split('\n');
      expect(after.length, before.length, reason: 'canvas $i');
      final changed = [for (var l = 0; l < before.length; l++) if (before[l] != after[l]) after[l]];
      expect(changed, hasLength(1), reason: 'canvas $i');
      expect(changed.single, contains('"id":"${moved.id}"'), reason: 'canvas $i');
    }
  });
}
