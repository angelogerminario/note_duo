import 'dart:typed_data';

import 'geometry.dart';
import 'model.dart';

// Ink on a canvas (CANVAS.md §4). A drawing is a set of strokes recorded in a reference box;
// the node's frame places (and scales) that box on the canvas.

/// What drew a stroke (CANVAS.md §2 "Pen types", §4): its file name is [name].
enum InkTool {
  /// Opaque, width follows pressure.
  pen,

  /// The highlighter: translucent, a chisel tip standing upright.
  marker,

  /// Opaque, even width (shapes are drawn with it).
  fineliner,

  /// A flat nib held at 45°: broad going down to the right, a hairline going up to the right.
  fountain,

  /// Led by the pressure, its ends tapered.
  brush,

  /// Grainy graphite, the width following the pressure a little.
  pencil;

  /// The tool a file names; an unknown one (a newer app's) draws as the pen.
  static InkTool named(String? name) {
    for (final tool in values) {
      if (tool.name == name) return tool;
    }
    return pen;
  }

  /// Drawn translucent over what is under it.
  bool get isHighlighter => this == marker;
}

/// One stroke. Points are `x, y, pressure` triples (pressure 0…1; mouse and finger use 0.5).
final class InkStroke {
  InkStroke({this.tool = InkTool.pen, this.color, this.width = 3, required this.points, this.recorded})
      : assert(points.length % 3 == 0),
        _text = null;

  InkStroke._(this.tool, this.color, this.width, this.points, this._text, this.recorded);

  /// A stroke read from a file, or null when [text] (its `p` field) isn't valid. The text is
  /// written back as it was read.
  static InkStroke? fromText(String text,
      {InkTool tool = InkTool.pen, CanvasColor? color, double width = 3, RecordedAt? recorded}) {
    final points = parsePoints(text);
    return points == null ? null : InkStroke._(tool, color, width, points, text, recorded);
  }

  final InkTool tool;

  /// Null = the theme's text color.
  final CanvasColor? color;
  final double width;

  /// `x, y, pressure` triples. Never modified.
  final Float64List points;

  /// Written during a recording: when (`rec`, `at`; CANVAS.md §4 "Recordings").
  final RecordedAt? recorded;

  final String? _text;

  int get length => points.length ~/ 3;
  bool get isEmpty => points.isEmpty;
  double x(int i) => points[3 * i];
  double y(int i) => points[3 * i + 1];
  double pressure(int i) => points[3 * i + 2];
  CanvasPoint point(int i) => CanvasPoint(points[3 * i], points[3 * i + 1]);

  InkStroke withColor(CanvasColor? color) => InkStroke._(tool, color, width, points, _text, recorded);

  /// The box around the stroke, its width included; null without points.
  CanvasRect? get bounds {
    if (points.isEmpty) return null;
    var minX = points[0], maxX = points[0], minY = points[1], maxY = points[1];
    for (var i = 3; i < points.length; i += 3) {
      final x = points[i], y = points[i + 1];
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    final half = width / 2;
    return CanvasRect.fromLTRB(minX - half, minY - half, maxX + half, maxY + half);
  }

  /// Points as integers in tenths: `x y p` of the first point, then the change to each next
  /// one (pressure 0…255). A stroke read from a file gives back the text it was read from.
  late final String pointText = _text ?? _format(points);

  static String _format(Float64List points) {
    final out = StringBuffer();
    var lastX = 0, lastY = 0, lastP = 0;
    for (var i = 0; i < points.length; i += 3) {
      final x = _tenths(points[i]), y = _tenths(points[i + 1]), p = _level(points[i + 2]);
      if (i > 0) out.write(' ');
      out
        ..write(x - lastX)
        ..write(' ')
        ..write(y - lastY)
        ..write(' ')
        ..write(p - lastP);
      lastX = x;
      lastY = y;
      lastP = p;
    }
    return out.toString();
  }

  static const _farthest = 1000000000000;

  /// Null when [text] isn't a list of integer triples.
  static Float64List? parsePoints(String text) {
    final numbers = <int>[];
    var i = 0;
    final n = text.length;
    while (i < n) {
      while (i < n && text.codeUnitAt(i) == 0x20) {
        i++;
      }
      if (i == n) break;
      var negative = false;
      final c = text.codeUnitAt(i);
      if (c == 0x2D || c == 0x2B) {
        negative = c == 0x2D;
        i++;
      }
      final start = i;
      var value = 0;
      while (i < n) {
        final d = text.codeUnitAt(i) - 0x30;
        if (d < 0 || d > 9) break;
        value = value * 10 + d;
        i++;
      }
      if (i == start || (i < n && text.codeUnitAt(i) != 0x20)) return null;
      numbers.add(negative ? -value : value);
    }
    if (numbers.length % 3 != 0) return null;
    final out = Float64List(numbers.length);
    var x = 0, y = 0, p = 0;
    for (var j = 0; j < numbers.length; j += 3) {
      x += numbers[j];
      y += numbers[j + 1];
      p += numbers[j + 2];
      // Past any canvas, or past what an int holds.
      if (x.abs() > _farthest || y.abs() > _farthest) return null;
      out[j] = x / 10;
      out[j + 1] = y / 10;
      out[j + 2] = p.clamp(0, 255) / 255;
    }
    return out;
  }

  /// The stroke as it will read back from a file (coordinates in tenths, width in hundredths).
  InkStroke get quantized {
    if (_text != null) return this;
    final out = Float64List(points.length);
    for (var i = 0; i < points.length; i += 3) {
      out[i] = _tenths(points[i]) / 10;
      out[i + 1] = _tenths(points[i + 1]) / 10;
      out[i + 2] = _level(points[i + 2]) / 255;
    }
    return InkStroke(tool: tool, color: color, width: roundedWidth, points: out, recorded: recorded);
  }

  /// The width as the file stores it.
  double get roundedWidth => (width * 100).roundToDouble() / 100;

  static int _tenths(double v) => (v * 10).round();
  static int _level(double pressure) => (pressure.clamp(0.0, 1.0) * 255).round();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! InkStroke ||
        other.tool != tool ||
        other.color != color ||
        other.width != width ||
        other.recorded != recorded ||
        other.points.length != points.length) {
      return false;
    }
    for (var i = 0; i < points.length; i++) {
      if (other.points[i] != points[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(tool, color, width, points.length, points.isEmpty ? 0 : points[0]);

  @override
  String toString() => 'InkStroke(${tool.name}, $length points)';
}

final class InkDrawing {
  InkDrawing({this.reference = CanvasRect.zero, Iterable<InkStroke> strokes = const [], this.text, this.textOf})
      : strokes = List.unmodifiable(strokes);

  /// The group label a drawing gets in the file, so its frame explains itself in Obsidian.
  static const obsidianLabel = 'Drawing';

  /// The `noteduo.ink` format this version reads and writes.
  static const formatVersion = 1;

  /// The box (in stroke coordinates) that the node's frame shows.
  final CanvasRect reference;
  final List<InkStroke> strokes;

  /// The handwriting read from the strokes (CANVAS.md §4 "Drawings"), kept while they change
  /// until they are read again; null: never read.
  final String? text;

  /// The [strokesKey] of the strokes [text] was read from.
  final String? textOf;

  /// The strokes, as 8 hex digits: FNV-1a (32 bits) over each stroke's point text and `\n`.
  String get strokesKey {
    var hash = 0x811c9dc5;
    void add(int unit) => hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    for (final stroke in strokes) {
      final text = stroke.pointText;
      for (var i = 0; i < text.length; i++) {
        add(text.codeUnitAt(i));
      }
      add(0x0a);
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Whether the strokes haven't been read as they are.
  bool get needsReading => strokes.isNotEmpty && textOf != strokesKey;

  /// [text] read from the strokes as they are now (trimmed; empty when nothing was read).
  InkDrawing withText(String text) =>
      InkDrawing(reference: reference, strokes: strokes, text: text.trim(), textOf: strokesKey);

  /// The text, if any, stays (stale until read again).
  InkDrawing copyWith({CanvasRect? reference, Iterable<InkStroke>? strokes}) => InkDrawing(
        reference: reference ?? this.reference,
        strokes: strokes ?? this.strokes,
        text: text,
        textOf: textOf,
      );

  /// Maps stroke coordinates to canvas coordinates for a node at [frame].
  InkPlacement placement(CanvasRect frame) => InkPlacement(
        scaleX: reference.width > 0 ? frame.width / reference.width : 1,
        scaleY: reference.height > 0 ? frame.height / reference.height : 1,
        reference: reference.origin,
        origin: frame.origin,
      );

  /// The box around all strokes, in stroke coordinates; null without strokes.
  CanvasRect? get strokeBounds => unionOf(strokes.map((s) => s.bounds).whereType<CanvasRect>());

  @override
  bool operator ==(Object other) =>
      other is InkDrawing &&
      other.reference == reference &&
      other.text == text &&
      other.textOf == textOf &&
      _listEquals(other.strokes, strokes);
  @override
  int get hashCode => Object.hash(reference, strokes.length, text);
  @override
  String toString() => 'InkDrawing($reference, ${strokes.length} strokes)';
}

final class InkPlacement {
  const InkPlacement({required this.scaleX, required this.scaleY, required this.reference, required this.origin});

  final double scaleX, scaleY;
  final CanvasPoint reference, origin;

  bool get isIdentityScale => (scaleX - 1).abs() < 1e-9 && (scaleY - 1).abs() < 1e-9;

  /// Stroke widths scale with the drawing.
  double get widthScale => (scaleX.abs() + scaleY.abs()) / 2;

  /// `x, y, pressure` [points] in canvas coordinates back in the drawing's own (a
  /// drawing squashed flat keeps its reference's line).
  Float64List pointsFromCanvas(Float64List points) {
    final out = Float64List(points.length);
    for (var i = 0; i + 2 < points.length; i += 3) {
      out[i] = scaleX == 0 ? reference.x : reference.x + (points[i] - origin.x) / scaleX;
      out[i + 1] = scaleY == 0 ? reference.y : reference.y + (points[i + 1] - origin.y) / scaleY;
      out[i + 2] = points[i + 2];
    }
    return out;
  }

  InkStroke strokeToCanvas(InkStroke stroke) {
    final p = stroke.points;
    final out = Float64List(p.length);
    for (var i = 0; i < p.length; i += 3) {
      out[i] = origin.x + (p[i] - reference.x) * scaleX;
      out[i + 1] = origin.y + (p[i + 1] - reference.y) * scaleY;
      out[i + 2] = p[i + 2];
    }
    return InkStroke(
        tool: stroke.tool,
        color: stroke.color,
        width: stroke.width * widthScale,
        points: out,
        recorded: stroke.recorded);
  }

  @override
  bool operator ==(Object other) =>
      other is InkPlacement &&
      other.scaleX == scaleX &&
      other.scaleY == scaleY &&
      other.reference == reference &&
      other.origin == origin;
  @override
  int get hashCode => Object.hash(scaleX, scaleY, reference, origin);
}

/// Shifts every point of [stroke] by ([dx], [dy]).
InkStroke translateStroke(InkStroke stroke, double dx, double dy) {
  final p = stroke.points;
  final out = Float64List(p.length);
  for (var i = 0; i < p.length; i += 3) {
    out[i] = p[i] + dx;
    out[i + 1] = p[i + 1] + dy;
    out[i + 2] = p[i + 2];
  }
  return InkStroke(tool: stroke.tool, color: stroke.color, width: stroke.width, points: out, recorded: stroke.recorded);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
