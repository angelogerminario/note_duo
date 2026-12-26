import 'dart:math';
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';

/// A canvas as Obsidian writes it, with keys this app doesn't know (`»` = a tab).
final obsidianSample = r'''
{
»"nodes":[
»»{"id":"g1","type":"group","x":-40,"y":-60,"width":700,"height":400,"label":"Plan","background":"bg.png","backgroundStyle":"cover"},
»»{"id":"a","type":"text","text":"# Hello\n\"quoted\" \\ ünïcode 🎉","x":0,"y":0,"width":250,"height":120,"color":"1","styleAttributes":{"shape":"pill"}},
»»{"id":"b","type":"file","file":"Projects/Duo.md","subpath":"#Goals","x":320,"y":0,"width":300,"height":300},
»»{"id":"c","type":"link","url":"https://example.com","x":0,"y":400,"width":300,"height":200,"color":"#ff8800"},
»»{"id":"z","type":"hologram","x":1,"y":2,"width":3,"height":4,"depth":9}
»],
»"edges":[
»»{"id":"e1","fromNode":"a","fromSide":"right","toNode":"b","toSide":"left","label":"leads to","color":"4"},
»»{"id":"e2","fromNode":"b","fromEnd":"arrow","toNode":"c","toEnd":"none","pathfindingMethod":"square"}
»],
»"metadata":{"version":"1.0-1.0","frontmatter":{}}
}'''
    .replaceAll('»', '\t');

/// `»` = a tab, `¶` = a newline.
String tabs(String text) => text.replaceAll('»', '\t').replaceAll('¶', '\n');

/// A stroke through (x, y) points at pressure 0.5.
InkStroke stroke(List<(double, double)> points, {double width = 4, CanvasColor? color, InkTool tool = InkTool.pen}) =>
    InkStroke(
      tool: tool,
      color: color,
      width: width,
      points: Float64List.fromList([for (final (x, y) in points) ...[x, y, 0.5]]),
    );

CanvasNode card(String id, double x, double y, [double w = 100, double h = 60]) =>
    CanvasNode(id: id, content: TextContent(id), frame: CanvasRect(x, y, w, h));

/// A canvas with every kind of node, arrows, ink and odd text, from a seed.
CanvasDoc randomDoc(int seed) {
  final r = Random(seed);
  const texts = ['', 'plain', '# H\n- [ ] task', 'quote " back \\ slash', 'tab\tnl\r\n', 'é🎉 ', '\u0001\u001f'];
  String text() => texts[r.nextInt(texts.length)] + (r.nextBool() ? '${r.nextInt(99)}' : '');
  CanvasColor? color() => switch (r.nextInt(4)) {
        0 => null,
        1 => CanvasColor.preset(1 + r.nextInt(6)),
        2 => CanvasColor.hex(r.nextInt(0x1000000)),
        _ => const CanvasColor('#abc'),
      };
  CanvasRect frame() =>
      CanvasRect(r.nextInt(2000) - 1000.0, r.nextInt(2000) - 1000.0, r.nextInt(500) + 1.0, r.nextInt(500) + 1.0);
  var doc = CanvasDoc();
  for (var i = 0, n = r.nextInt(8); i < n; i++) {
    final content = switch (r.nextInt(5)) {
      0 => TextContent(text()),
      1 => FileContent('Folder/${text()}.md', subpath: r.nextBool() ? '#${text()}' : null),
      2 => LinkContent('https://example.com/${r.nextInt(99)}'),
      3 => GroupContent(label: r.nextBool() ? text() : null),
      _ => UnknownContent('kind${r.nextInt(3)}'),
    };
    final label = content is GroupContent ? content.label : null;
    doc = doc.add(CanvasNode(
      id: 'n$i',
      content: label == '' ? const GroupContent() : content,
      frame: frame(),
      color: color(),
    ));
  }
  for (var i = 0, n = r.nextInt(4); i < n; i++) {
    final points = [for (var j = 0, m = 1 + r.nextInt(6); j < m; j++) (r.nextDouble() * 600 - 300, r.nextDouble() * 600)];
    final added = doc.addStroke(InkStroke(
      tool: r.nextBool() ? InkTool.pen : InkTool.marker,
      color: color(),
      width: 0.5 + r.nextDouble() * 8,
      points: Float64List.fromList([for (final (x, y) in points) ...[x, y, r.nextDouble()]]),
    ));
    doc = added!.doc;
  }
  final ids = [for (final node in doc.nodes) node.id];
  for (var i = 0, n = ids.length < 2 ? 0 : r.nextInt(5); i < n; i++) {
    final label = text();
    doc = doc.copyWith(edges: [
      ...doc.edges,
      CanvasEdge(
        id: 'e$i',
        fromNode: ids[r.nextInt(ids.length)],
        fromSide: r.nextBool() ? null : CanvasSide.values[r.nextInt(4)],
        fromEnd: CanvasEdgeEnd.values[r.nextInt(2)],
        toNode: ids[r.nextInt(ids.length)],
        toSide: r.nextBool() ? null : CanvasSide.values[r.nextInt(4)],
        toEnd: CanvasEdgeEnd.values[r.nextInt(2)],
        color: color(),
        label: label.isEmpty ? null : label,
      ),
    ]);
  }
  return doc;
}
