import 'dart:math' as math;

import 'geometry.dart';
import 'ink.dart';
import 'json.dart';
import 'model.dart';
import 'paper.dart';

// Reads and writes `.canvas` files. Writing starts from what was read, so keys we don't know
// (other apps' and plugins' data) survive, in place. Output looks like Obsidian's: tabs, one
// node per line.

CanvasDoc decodeCanvas(String text) {
  if (isBlankJson(text)) return CanvasDoc();
  final root = parseJson(text);
  if (root is! Map<String, Object?>) throw const FormatException('Not a canvas: the file is not a JSON object');
  return decodeCanvasRoot(root);
}

/// A canvas from its parsed JSON object.
CanvasDoc decodeCanvasRoot(JsonObject root) {
  final raw = JsonObject.of(root)
    ..['nodes'] = const <Object?>[]
    ..['edges'] = const <Object?>[];
  final seen = <String>{};
  final nodes = <CanvasNode>[];
  CanvasPaper? paper;
  var paperIndex = 0;
  for (final item in _list(root['nodes'])) {
    final object = jsonObject(item);
    if (object == null) continue;
    if (paper == null) {
      if (paperFromJson(object) case final pages? when seen.add(pages.id)) {
        (paper, paperIndex) = (pages, nodes.length);
        continue;
      }
    }
    var node = nodeFromJson(object);
    if (!seen.add(node.id)) {
      node = node.copyWith(id: CanvasId.make());
      seen.add(node.id);
    }
    nodes.add(node);
  }
  final edges = <CanvasEdge>[
    for (final item in _list(root['edges']))
      if (jsonObject(item) case final object?) ?edgeFromJson(object),
  ];
  return CanvasDoc(nodes: nodes, edges: edges, raw: Map.unmodifiable(raw), paper: paper, paperIndex: paperIndex);
}

List<Object?> _list(Object? value) => value is List<Object?> ? value : const [];

String encodeCanvas(CanvasDoc doc) {
  final root = JsonObject.of(doc.raw)
    ..putIfAbsent('nodes', () => null)
    ..putIfAbsent('edges', () => null);
  final out = StringBuffer('{\n');
  var i = 0;
  for (final MapEntry(:key, :value) in root.entries) {
    out.write('\t');
    writeJsonString(key, out);
    out.write(':');
    switch (key) {
      case 'nodes':
        final nodes = doc.nodes.map(nodeToJson).toList();
        if (doc.paper case final paper?) nodes.insert(doc.paperIndex.clamp(0, nodes.length), paperToJson(paper));
        _writeList(nodes, out);
      case 'edges':
        _writeList(doc.edges.map(edgeToJson), out);
      default:
        writeJson(value, out);
    }
    out.write(++i == root.length ? '\n' : ',\n');
  }
  out.write('}');
  return out.toString();
}

void _writeList(Iterable<JsonObject> items, StringBuffer out) {
  var first = true;
  for (final item in items) {
    out.write(first ? '[\n\t\t' : ',\n\t\t');
    first = false;
    writeJson(item, out);
  }
  out.write(first ? '[]' : '\n\t]');
}

/// `""` when the file had [key] as an empty string (it means "none" too, and is written back
/// as read), else null.
String? _empty(JsonObject raw, String key) => jsonString(raw, key) == '' ? '' : null;

/// Sets [key], or removes it when [value] is null.
void _put(JsonObject out, String key, Object? value) {
  if (value == null) {
    out.remove(key);
  } else {
    out[key] = value;
  }
}

CanvasColor? _color(JsonObject json) {
  final raw = jsonString(json, 'color');
  return raw == null || raw.isEmpty ? null : CanvasColor(raw);
}

// MARK: Nodes

bool _leavesVault(String path) =>
    path.contains('\x00') || path.replaceAll(r'\', '/').split('/').contains('..');

CanvasNode nodeFromJson(JsonObject json) {
  final type = jsonString(json, 'type') ?? 'text';
  final CanvasContent content = switch (type) {
    'text' => TextContent(jsonString(json, 'text') ?? ''),
    // Nothing outside the vault is shown or opened; the card is written back as it was.
    'file' when _leavesVault(jsonString(json, 'file') ?? '') => UnknownContent(type),
    'file' => FileContent(jsonString(json, 'file') ?? '', subpath: jsonString(json, 'subpath')),
    'link' => LinkContent(jsonString(json, 'url') ?? ''),
    'group' => switch (inkFromJson(jsonObject(jsonObject(json['noteduo'])?['ink']))) {
        final drawing? => InkContent(drawing),
        null => GroupContent(label: jsonString(json, 'label')),
      },
    _ => UnknownContent(type),
  };
  final app = jsonObject(json['noteduo']);
  final rec = app == null ? null : jsonString(app, 'rec');
  final at = app == null ? null : jsonNumber(app, 'at');
  return CanvasNode(
    id: jsonString(json, 'id'),
    content: content,
    recorded: rec == null || at == null ? null : RecordedAt(rec, at.round()),
    frame: CanvasRect(
      jsonNumber(json, 'x') ?? 0,
      jsonNumber(json, 'y') ?? 0,
      math.max(0, jsonNumber(json, 'width') ?? 0),
      math.max(0, jsonNumber(json, 'height') ?? 0),
    ),
    color: _color(json),
    raw: Map.unmodifiable(json),
  );
}

JsonObject nodeToJson(CanvasNode node) {
  final out = JsonObject.of(node.raw)..['id'] = node.id;
  switch (node.content) {
    case TextContent(:final text):
      out
        ..['type'] = 'text'
        ..['text'] = text;
    case FileContent(:final path, :final subpath):
      out
        ..['type'] = 'file'
        ..['file'] = path;
      _put(out, 'subpath', subpath);
    case LinkContent(:final url):
      out
        ..['type'] = 'link'
        ..['url'] = url;
    case GroupContent(:final label):
      out['type'] = 'group';
      _put(out, 'label', label == null || label.isEmpty ? _empty(node.raw, 'label') : label);
    case InkContent(:final drawing):
      out['type'] = 'group';
      // Obsidian shows a drawing as a group; the label says what the frame is (a name given
      // there is kept).
      if ((jsonString(out, 'label') ?? '').isEmpty) out['label'] = InkDrawing.obsidianLabel;
      out['noteduo'] = JsonObject.of(jsonObject(out['noteduo']) ?? const {})..['ink'] = inkToJson(drawing);
    case UnknownContent(:final type):
      out['type'] = type;
  }
  final frame = node.frame;
  out
    ..['x'] = frame.left.roundToDouble()
    ..['y'] = frame.top.roundToDouble()
    ..['width'] = frame.width.roundToDouble()
    ..['height'] = frame.height.roundToDouble();
  _put(out, 'color', node.color?.raw ?? _empty(node.raw, 'color'));
  _putRecorded(out, node.recorded);
  return out;
}

/// A card's recording time in its `noteduo` (the other `noteduo` keys kept; the key goes when
/// nothing is left in it).
void _putRecorded(JsonObject out, RecordedAt? recorded) {
  final app = JsonObject.of(jsonObject(out['noteduo']) ?? const {});
  if (recorded == null) {
    if (!app.containsKey('rec') && !app.containsKey('at')) return;
    app
      ..remove('rec')
      ..remove('at');
  } else {
    app
      ..['rec'] = recorded.recording
      ..['at'] = recorded.ms;
  }
  _put(out, 'noteduo', app.isEmpty ? null : app);
}

// MARK: Edges

CanvasEdge? edgeFromJson(JsonObject json) {
  final from = jsonString(json, 'fromNode'), to = jsonString(json, 'toNode');
  if (from == null || to == null) return null;
  final label = jsonString(json, 'label');
  return CanvasEdge(
    id: jsonString(json, 'id'),
    fromNode: from,
    fromSide: CanvasSide.parse(jsonString(json, 'fromSide')),
    fromEnd: CanvasEdgeEnd.parse(jsonString(json, 'fromEnd')) ?? CanvasEdgeEnd.none,
    toNode: to,
    toSide: CanvasSide.parse(jsonString(json, 'toSide')),
    toEnd: CanvasEdgeEnd.parse(jsonString(json, 'toEnd')) ?? CanvasEdgeEnd.arrow,
    color: _color(json),
    label: label == null || label.isEmpty ? null : label,
    raw: Map.unmodifiable(json),
  );
}

JsonObject edgeToJson(CanvasEdge edge) {
  final out = JsonObject.of(edge.raw)
    ..['id'] = edge.id
    ..['fromNode'] = edge.fromNode;
  _put(out, 'fromSide', edge.fromSide?.name);
  // The defaults (no arrow at the start, an arrow at the end) are left out, as Obsidian does,
  // unless the file spelled them out (written back as read).
  String? end(String key, CanvasEdgeEnd value, CanvasEdgeEnd byDefault) =>
      value == byDefault && jsonString(edge.raw, key) != value.name ? null : value.name;
  _put(out, 'fromEnd', end('fromEnd', edge.fromEnd, CanvasEdgeEnd.none));
  out['toNode'] = edge.toNode;
  _put(out, 'toSide', edge.toSide?.name);
  _put(out, 'toEnd', end('toEnd', edge.toEnd, CanvasEdgeEnd.arrow));
  _put(out, 'color', edge.color?.raw ?? _empty(edge.raw, 'color'));
  _put(out, 'label', edge.label == null || edge.label!.isEmpty ? _empty(edge.raw, 'label') : edge.label);
  return out;
}

// MARK: Ink

/// Null for a newer format or a damaged field (the node is then shown as a plain group and
/// written back untouched).
InkDrawing? inkFromJson(JsonObject? json) {
  if (json == null || (jsonNumber(json, 'v') ?? 1) > InkDrawing.formatVersion) return null;
  final list = json['strokes'];
  if (list is! List<Object?>) return null;
  final strokes = <InkStroke>[];
  for (final item in list) {
    final object = jsonObject(item);
    final text = object == null ? null : jsonString(object, 'p');
    if (object == null || text == null) return null;
    final stroke = InkStroke.fromText(
      text,
      tool: InkTool.named(jsonString(object, 't')),
      color: switch (jsonString(object, 'c')) { final c? => CanvasColor(c), null => null },
      width: jsonNumber(object, 's') ?? 3,
      recorded: switch ((jsonString(object, 'rec'), jsonNumber(object, 'at'))) {
        (final rec?, final at?) => RecordedAt(rec, at.round()),
        _ => null,
      },
    );
    if (stroke == null) return null;
    strokes.add(stroke);
  }
  return InkDrawing(
    reference: CanvasRect(
      jsonNumber(json, 'x') ?? 0,
      jsonNumber(json, 'y') ?? 0,
      jsonNumber(json, 'w') ?? 0,
      jsonNumber(json, 'h') ?? 0,
    ),
    strokes: strokes,
    text: jsonString(json, 'text'),
    textOf: jsonString(json, 'textOf'),
  );
}

JsonObject inkToJson(InkDrawing drawing) => {
      'v': InkDrawing.formatVersion,
      'x': drawing.reference.left,
      'y': drawing.reference.top,
      'w': drawing.reference.width,
      'h': drawing.reference.height,
      'text': ?drawing.text,
      'textOf': ?drawing.textOf,
      'strokes': [for (final stroke in drawing.strokes) strokeToJson(stroke)],
    };

JsonObject strokeToJson(InkStroke stroke) => {
      't': stroke.tool.name,
      if (stroke.color case final color?) 'c': color.raw,
      's': stroke.roundedWidth,
      if (stroke.recorded case final recorded?) ...{'rec': recorded.recording, 'at': recorded.ms},
      'p': stroke.pointText,
    };
