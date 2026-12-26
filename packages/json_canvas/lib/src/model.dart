import 'dart:math' as math;

import 'codec.dart';
import 'geometry.dart';
import 'ink.dart';
import 'json.dart';
import 'paper.dart';

// The canvas model: a JSON Canvas 1.0 document (what Obsidian reads and writes) plus ink
// drawings. Values are immutable: every edit returns a new document, so history keeps
// snapshots and a UI compares states. See docs/formats/CANVAS.md.

/// A JSON Canvas color: a preset `"1"`…`"6"` (red, orange, yellow, green, cyan, purple) or
/// `#RRGGBB`.
final class CanvasColor {
  const CanvasColor(this.raw);

  CanvasColor.preset(int number) : raw = '$number';

  CanvasColor.hex(int rgb) : raw = '#${(rgb & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

  final String raw;

  /// 1…6 for a preset color.
  int? get preset {
    if (raw.length != 1) return null;
    final n = raw.codeUnitAt(0) - 0x30;
    return n >= 1 && n <= 6 ? n : null;
  }

  /// `0xRRGGBB` for a hex color (`#RGB` is accepted too).
  int? get rgb {
    if (!raw.startsWith('#') || !_hexDigits.hasMatch(raw.substring(1))) return null;
    final digits = raw.substring(1);
    final value = int.parse(digits, radix: 16);
    if (digits.length == 6) return value;
    if (digits.length == 3) {
      final r = (value >> 8) & 0xF, g = (value >> 4) & 0xF, b = value & 0xF;
      return (r * 17) << 16 | (g * 17) << 8 | (b * 17);
    }
    return null;
  }

  static final _hexDigits = RegExp(r'^[0-9a-fA-F]+$');

  @override
  bool operator ==(Object other) => other is CanvasColor && other.raw == raw;
  @override
  int get hashCode => raw.hashCode;
  @override
  String toString() => 'CanvasColor($raw)';
}

enum CanvasSide {
  top,
  right,
  bottom,
  left;

  /// Unit vector pointing out of the card.
  CanvasPoint get normal => switch (this) {
        top => const CanvasPoint(0, -1),
        right => const CanvasPoint(1, 0),
        bottom => const CanvasPoint(0, 1),
        left => const CanvasPoint(-1, 0),
      };

  /// The middle of this side of [rect].
  CanvasPoint anchor(CanvasRect rect) => switch (this) {
        top => CanvasPoint(rect.centerX, rect.top),
        right => CanvasPoint(rect.right, rect.centerY),
        bottom => CanvasPoint(rect.centerX, rect.bottom),
        left => CanvasPoint(rect.left, rect.centerY),
      };

  /// The side of [rect] nearest to [point] (the first of equals, in declaration order).
  static CanvasSide nearest(CanvasRect rect, CanvasPoint point) =>
      values.reduce((a, b) => b.anchor(rect).distanceTo(point) < a.anchor(rect).distanceTo(point) ? b : a);

  static CanvasSide? parse(String? name) => switch (name) {
        'top' => top,
        'right' => right,
        'bottom' => bottom,
        'left' => left,
        _ => null,
      };
}

enum CanvasEdgeEnd {
  none,
  arrow;

  static CanvasEdgeEnd? parse(String? name) => switch (name) {
        'none' => none,
        'arrow' => arrow,
        _ => null,
      };
}

/// Which ends of an arrow carry an arrowhead.
enum CanvasEdgeDirection { none, forward, backward, both }

/// What a node shows.
sealed class CanvasContent {
  const CanvasContent();
}

/// Markdown.
final class TextContent extends CanvasContent {
  const TextContent(this.text);
  final String text;
  @override
  bool operator ==(Object other) => other is TextContent && other.text == text;
  @override
  int get hashCode => Object.hash('text', text);
  @override
  String toString() => 'text(${text.length} chars)';
}

/// A vault file (vault-relative path), optionally a heading or block inside it (`#Heading`).
final class FileContent extends CanvasContent {
  const FileContent(this.path, {this.subpath});
  final String path;
  final String? subpath;
  @override
  bool operator ==(Object other) => other is FileContent && other.path == path && other.subpath == subpath;
  @override
  int get hashCode => Object.hash(path, subpath);
  @override
  String toString() => 'file($path${subpath ?? ''})';
}

final class LinkContent extends CanvasContent {
  const LinkContent(this.url);
  final String url;
  @override
  bool operator ==(Object other) => other is LinkContent && other.url == url;
  @override
  int get hashCode => Object.hash('link', url);
  @override
  String toString() => 'link($url)';
}

final class GroupContent extends CanvasContent {
  const GroupContent({this.label});
  final String? label;
  @override
  bool operator ==(Object other) => other is GroupContent && other.label == label;
  @override
  int get hashCode => Object.hash('group', label);
  @override
  String toString() => 'group(${label ?? ''})';
}

/// Pen strokes. Written as a `group` node with a `noteduo.ink` field.
final class InkContent extends CanvasContent {
  const InkContent(this.drawing);
  final InkDrawing drawing;
  @override
  bool operator ==(Object other) => other is InkContent && other.drawing == drawing;
  @override
  int get hashCode => drawing.hashCode;
  @override
  String toString() => 'ink(${drawing.strokes.length} strokes)';
}

/// A node type this version doesn't know. Kept as it is.
final class UnknownContent extends CanvasContent {
  const UnknownContent(this.type);
  final String type;
  @override
  bool operator ==(Object other) => other is UnknownContent && other.type == type;
  @override
  int get hashCode => Object.hash('unknown', type);
  @override
  String toString() => 'unknown($type)';
}

/// When something was written during a recording (CANVAS.md §4 "Recordings"): the recording
/// card's node id and the milliseconds into it.
final class RecordedAt {
  const RecordedAt(this.recording, this.ms);

  final String recording;
  final int ms;

  @override
  bool operator ==(Object other) => other is RecordedAt && other.recording == recording && other.ms == ms;
  @override
  int get hashCode => Object.hash(recording, ms);
  @override
  String toString() => 'RecordedAt($recording, $ms)';
}

final class CanvasNode {
  /// [raw] is the node as read from the file: unknown keys and key order live there. It is
  /// never modified.
  CanvasNode({String? id, required this.content, required this.frame, this.color, this.recorded, this.raw = const {}})
      : id = id ?? CanvasId.make();

  final String id;
  final CanvasContent content;
  final CanvasRect frame;
  final CanvasColor? color;

  /// A text card typed during a recording: when (`noteduo.rec`, `noteduo.at`).
  final RecordedAt? recorded;
  final JsonObject raw;

  bool get isGroup => content is GroupContent;
  bool get isInk => content is InkContent;
  InkDrawing? get ink => switch (content) { InkContent(:final drawing) => drawing, _ => null };
  String? get text => switch (content) { TextContent(:final text) => text, _ => null };

  /// Cards: everything that isn't a group or a drawing.
  bool get isCard => !isGroup && !isInk;

  CanvasNode copyWith({String? id, CanvasContent? content, CanvasRect? frame}) => CanvasNode(
        id: id ?? this.id,
        content: content ?? this.content,
        frame: frame ?? this.frame,
        color: color,
        recorded: recorded,
        raw: raw,
      );

  CanvasNode withColor(CanvasColor? color) =>
      CanvasNode(id: id, content: content, frame: frame, color: color, recorded: recorded, raw: raw);

  CanvasNode withRecorded(RecordedAt? recorded) =>
      CanvasNode(id: id, content: content, frame: frame, color: color, recorded: recorded, raw: raw);

  @override
  bool operator ==(Object other) =>
      other is CanvasNode &&
      other.id == id &&
      other.content == content &&
      other.frame == frame &&
      other.color == color &&
      other.recorded == recorded &&
      jsonEquals(other.raw, raw);
  @override
  int get hashCode => Object.hash(id, content, frame);
  @override
  String toString() => 'CanvasNode($id, $content, $frame)';
}

final class CanvasEdge {
  CanvasEdge({
    String? id,
    required this.fromNode,
    this.fromSide,
    this.fromEnd = CanvasEdgeEnd.none,
    required this.toNode,
    this.toSide,
    this.toEnd = CanvasEdgeEnd.arrow,
    this.color,
    this.label,
    this.raw = const {},
  }) : id = id ?? CanvasId.make();

  final String id;
  final String fromNode, toNode;

  /// Null = the nearest side (as Obsidian does).
  final CanvasSide? fromSide, toSide;
  final CanvasEdgeEnd fromEnd, toEnd;
  final CanvasColor? color;
  final String? label;

  /// The edge as read from the file (unknown keys, key order). Never modified.
  final JsonObject raw;

  CanvasEdgeDirection get direction => switch ((fromEnd, toEnd)) {
        (CanvasEdgeEnd.none, CanvasEdgeEnd.none) => CanvasEdgeDirection.none,
        (CanvasEdgeEnd.none, CanvasEdgeEnd.arrow) => CanvasEdgeDirection.forward,
        (CanvasEdgeEnd.arrow, CanvasEdgeEnd.none) => CanvasEdgeDirection.backward,
        (CanvasEdgeEnd.arrow, CanvasEdgeEnd.arrow) => CanvasEdgeDirection.both,
      };

  CanvasEdge _with({
    String? id,
    String? fromNode,
    CanvasSide? Function()? fromSide,
    CanvasEdgeEnd? fromEnd,
    String? toNode,
    CanvasSide? Function()? toSide,
    CanvasEdgeEnd? toEnd,
    CanvasColor? Function()? color,
    String? Function()? label,
  }) =>
      CanvasEdge(
        id: id ?? this.id,
        fromNode: fromNode ?? this.fromNode,
        fromSide: fromSide == null ? this.fromSide : fromSide(),
        fromEnd: fromEnd ?? this.fromEnd,
        toNode: toNode ?? this.toNode,
        toSide: toSide == null ? this.toSide : toSide(),
        toEnd: toEnd ?? this.toEnd,
        color: color == null ? this.color : color(),
        label: label == null ? this.label : label(),
        raw: raw,
      );

  CanvasEdge copyWith({String? id, String? fromNode, String? toNode}) =>
      _with(id: id, fromNode: fromNode, toNode: toNode);

  /// Re-attaches the start: another node and/or side (null side = the nearest one).
  CanvasEdge withFrom(String node, CanvasSide? side) => _with(fromNode: node, fromSide: () => side);
  CanvasEdge withTo(String node, CanvasSide? side) => _with(toNode: node, toSide: () => side);
  CanvasEdge withColor(CanvasColor? color) => _with(color: () => color);
  CanvasEdge withLabel(String? label) => _with(label: () => label);

  CanvasEdge withDirection(CanvasEdgeDirection direction) => _with(
        fromEnd: direction == CanvasEdgeDirection.backward || direction == CanvasEdgeDirection.both
            ? CanvasEdgeEnd.arrow
            : CanvasEdgeEnd.none,
        toEnd: direction == CanvasEdgeDirection.forward || direction == CanvasEdgeDirection.both
            ? CanvasEdgeEnd.arrow
            : CanvasEdgeEnd.none,
      );

  @override
  bool operator ==(Object other) =>
      other is CanvasEdge &&
      other.id == id &&
      other.fromNode == fromNode &&
      other.toNode == toNode &&
      other.fromSide == fromSide &&
      other.toSide == toSide &&
      other.fromEnd == fromEnd &&
      other.toEnd == toEnd &&
      other.color == color &&
      other.label == label &&
      jsonEquals(other.raw, raw);
  @override
  int get hashCode => Object.hash(id, fromNode, toNode);
  @override
  String toString() => 'CanvasEdge($id, $fromNode → $toNode)';
}

/// A canvas page. [nodes] are in file order, which is the stacking order (last on top).
final class CanvasDoc {
  /// [raw] holds the top-level keys other than `nodes`/`edges`, as read. [paper]: the pages
  /// of a paper canvas, written as a node at [paperIndex] among [nodes].
  CanvasDoc({
    Iterable<CanvasNode> nodes = const [],
    Iterable<CanvasEdge> edges = const [],
    this.raw = const {},
    this.paper,
    this.paperIndex = 0,
  })  : nodes = List.unmodifiable(nodes),
        edges = List.unmodifiable(edges);

  /// Reads a `.canvas` file. An empty file is an empty canvas (Obsidian makes new canvases so).
  /// Throws a [FormatException] for text that isn't a JSON object.
  factory CanvasDoc.decode(String text) => decodeCanvas(text);

  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final JsonObject raw;

  /// The pages, on a paper canvas (CANVAS.md §4 "Paper"); null: an endless canvas.
  final CanvasPaper? paper;
  final int paperIndex;

  bool get isPaper => paper != null;

  /// The file text, written the way Obsidian writes it (tabs, one node per line); keys this
  /// version doesn't know are written back where they were.
  String encode() => encodeCanvas(this);

  CanvasDoc copyWith({Iterable<CanvasNode>? nodes, Iterable<CanvasEdge>? edges}) => CanvasDoc(
        nodes: nodes ?? this.nodes,
        edges: edges ?? this.edges,
        raw: raw,
        paper: paper,
        paperIndex: paperIndex,
      );

  /// The canvas with [paper] as its pages (null: endless).
  CanvasDoc withPaper(CanvasPaper? paper) =>
      CanvasDoc(nodes: nodes, edges: edges, raw: raw, paper: paper, paperIndex: paperIndex);

  /// On a paper canvas, one empty page kept after the last page with something on it.
  CanvasDoc grown() {
    final paper = this.paper;
    if (paper == null) return this;
    final next = paper.grownFor(nodes);
    return identical(next, paper) ? this : withPaper(next);
  }

  CanvasNode? node(String id) {
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }

  CanvasEdge? edge(String id) {
    for (final edge in edges) {
      if (edge.id == id) return edge;
    }
    return null;
  }

  bool get isEmpty => nodes.isEmpty && edges.isEmpty;

  /// The box around everything, or null for an empty canvas.
  CanvasRect? get contentBounds => unionOf(nodes.map((n) => n.frame));

  int get strokeCount => nodes.fold(0, (sum, n) => sum + (n.ink?.strokes.length ?? 0));

  @override
  bool operator ==(Object other) =>
      other is CanvasDoc &&
      _listEquals(other.nodes, nodes) &&
      _listEquals(other.edges, edges) &&
      other.paper == paper &&
      other.paperIndex == paperIndex &&
      jsonEquals(other.raw, raw);
  @override
  int get hashCode => Object.hash(nodes.length, edges.length, nodes.isEmpty ? null : nodes.first.id);
  @override
  String toString() => 'CanvasDoc(${nodes.length} nodes, ${edges.length} edges)';
}

abstract final class CanvasId {
  static final _random = math.Random.secure();

  /// 16 hex digits, like Obsidian's ids.
  static String make() {
    final high = _random.nextInt(1 << 32), low = _random.nextInt(1 << 32);
    return high.toRadixString(16).padLeft(8, '0') + low.toRadixString(16).padLeft(8, '0');
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
