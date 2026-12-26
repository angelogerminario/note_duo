import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// What a "New" tile makes, and the sketch of it the tile draws.
enum NewKind { note, canvas, paper, flashcards, board, folder }

/// The sketch inside a tile, in the theme's colors: a note's heading and lines; a canvas's dot grid
/// fading out, three cards (a note, one tinted, a small one) and the curves between them; a deck's
/// cards; a board's lanes; a folder's rows.
class NewTileSketch extends CustomPainter {
  NewTileSketch(
    this.kind,
    this.colors,
    this.scaling, {
    this.roundness = 1,
    this.shade = const Color(0x21000000),
  });

  final NewKind kind;
  final FColors colors;
  final double scaling;

  /// The theme's roundness (Appearance › Corners): the sketch's corners follow it.
  final double roundness;

  /// Under a card: the theme's shade.
  final Color shade;

  Color get _ink => colors.foreground.withValues(alpha: 0.16);
  Color get _strong => colors.foreground.withValues(alpha: 0.32);

  void _capsule(Canvas canvas, Offset at, double width, double height, Color color) => canvas.drawRRect(
    RRect.fromRectAndRadius(at & Size(math.max(0, width), height), Radius.circular(height / 2)),
    Paint()..color = color,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    switch (kind) {
      case NewKind.note:
        _note(canvas, size);
      case NewKind.canvas:
        _canvas(canvas, size);
      case NewKind.paper:
        _paper(canvas, size);
      case NewKind.flashcards:
        _flashcards(canvas, size);
      case NewKind.board:
        _board(canvas, size);
      case NewKind.folder:
        _folder(canvas, size);
    }
  }

  void _note(Canvas canvas, Size size) {
    final s = scaling;
    _capsule(canvas, Offset.zero, 46 * s, 7 * s, _strong);
    var y = 15 * s;
    for (final fraction in const [1.0, 0.85, 0.95, 0.5]) {
      _capsule(canvas, Offset(0, y), size.width * fraction, 5 * s, _ink);
      y += 13 * s;
    }
  }

  void _folder(Canvas canvas, Size size) {
    final s = scaling;
    for (var row = 0; row < 3; row++) {
      final top = row * 22 * s;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, top, 14 * s, 14 * s), Radius.circular(3 * s * roundness)),
        Paint()..color = colors.primary.withValues(alpha: row == 0 ? 0.7 : 0.3),
      );
      final room = size.width - 22 * s;
      _capsule(canvas, Offset(22 * s, top + 4.5 * s), math.min((row == 1 ? 34 : 48) * s, room), 5 * s, _ink);
    }
  }

  void _canvas(Canvas canvas, Size size) {
    final s = scaling;
    // The dot grid, fading out from a little above and left of the middle.
    final middle = Offset(size.width * 0.45, size.height * 0.4);
    final reach = math.max(size.width, size.height) * 0.62;
    final step = 9 * s;
    final dot = Paint();
    for (var x = step / 2; x <= size.width; x += step) {
      for (var y = step / 2; y <= size.height; y += step) {
        final fade = 1 - (Offset(x, y) - middle).distance / reach;
        if (fade <= 0) continue;
        dot.color = colors.foreground.withValues(alpha: 0.12 * fade);
        canvas.drawCircle(Offset(x, y), 0.7 * s, dot);
      }
    }
    Rect scaled(double l, double t, double w, double h) =>
        Rect.fromLTWH(l * size.width, t * size.height, w * size.width, h * size.height);
    final note = scaled(0, 0.02, 0.62, 0.3);
    final tinted = scaled(0.52, 0.42, 0.48, 0.2);
    final small = scaled(0.04, 0.66, 0.36, 0.15);
    _connector(canvas, note.bottomCenter, tinted.centerLeft, colors.primary.withValues(alpha: 0.7));
    _connector(canvas, tinted.bottomCenter, small.centerRight, colors.foreground.withValues(alpha: 0.3));
    _card(
      canvas,
      note,
      lines: [
        (note.width * 0.5, 4, _strong),
        (note.width * 0.9 - 12 * s, 3, _faint),
        (note.width * 0.7 - 12 * s, 3, _faint),
      ],
    );
    _card(
      canvas,
      tinted,
      tint: colors.primary,
      lines: [(tinted.width * 0.6, 3, colors.primary.withValues(alpha: 0.55))],
    );
    _card(canvas, small, lines: [(small.width * 0.6, 3, _faint)]);
  }

  Color get _faint => colors.foreground.withValues(alpha: 0.14);

  /// A lined page with a line of handwriting, on the tile's sheet.
  void _paper(Canvas canvas, Size size) {
    final s = scaling;
    final step = 11 * s;
    final rule = Paint()
      ..color = colors.foreground.withValues(alpha: 0.12)
      ..strokeWidth = s;
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    // A scribble sitting on the second and third rules.
    final ink = Paint()
      ..color = colors.primary.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Path scribble(double base, double length) {
      final path = Path()..moveTo(2 * s, base);
      for (var x = 2 * s; x < length; x += 7 * s) {
        path.relativeQuadraticBezierTo(2 * s, -7 * s, 3.5 * s, 0);
        path.relativeQuadraticBezierTo(1.5 * s, 5 * s, 3.5 * s, 0);
      }
      return path;
    }

    canvas.drawPath(scribble(2 * step - s, size.width * 0.75), ink);
    canvas.drawPath(
      scribble(3 * step - s, size.width * 0.45),
      ink..color = colors.foreground.withValues(alpha: 0.3),
    );
  }

  /// A deck: a card over the two behind it, its question's line and the start of another.
  void _flashcards(Canvas canvas, Size size) {
    final s = scaling;
    Rect scaled(double l, double t, double w, double h) =>
        Rect.fromLTWH(l * size.width, t * size.height, w * size.width, h * size.height);
    _card(canvas, scaled(0.16, 0.04, 0.68, 0.5), lines: const []);
    _card(canvas, scaled(0.08, 0.15, 0.84, 0.55), lines: const []);
    final front = scaled(0, 0.28, 1, 0.66);
    _card(
      canvas,
      front,
      tint: colors.primary,
      lines: [
        (front.width * 0.6, 4, colors.primary.withValues(alpha: 0.6)),
        (front.width * 0.8 - 12 * s, 3, _faint),
      ],
    );
  }

  /// A Kanban board: three lanes side by side, plain cards in each, the middle one's first tinted.
  void _board(Canvas canvas, Size size) {
    final s = scaling;
    final gap = 4 * s;
    final lane = (size.width - 2 * gap) / 3;
    const heights = [
      [0.26, 0.2, 0.16],
      [0.3, 0.2],
      [0.2],
    ];
    for (var l = 0; l < 3; l++) {
      final left = l * (lane + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 0, lane, size.height),
          Radius.circular(4 * s * roundness),
        ),
        Paint()..color = colors.foreground.withValues(alpha: 0.05),
      );
      _capsule(canvas, Offset(left + 3 * s, 4 * s), lane * 0.55, 3 * s, _strong);
      var top = 12 * s;
      for (final (c, h) in heights[l].indexed) {
        final rect = Rect.fromLTWH(left + 2 * s, top, lane - 4 * s, size.height * h);
        _card(canvas, rect, tint: l == 1 && c == 0 ? colors.primary : null, lines: const []);
        top = rect.bottom + gap;
      }
    }
  }

  /// A soft S-curve between two card edges, with a dot at each end.
  void _connector(Canvas canvas, Offset from, Offset to, Color color) {
    final s = scaling;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(from.dx, (from.dy + to.dy) / 2 + 6 * s, (from.dx + to.dx) / 2, to.dy, to.dx, to.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * s
        ..strokeCap = StrokeCap.round,
    );
    for (final end in [from, to]) {
      canvas.drawCircle(end, 1.5 * s, Paint()..color = color);
    }
  }

  /// A card with a soft shadow and its [lines] (a width, a height in points, a color).
  void _card(Canvas canvas, Rect rect, {Color? tint, required List<(double, double, Color)> lines}) {
    final s = scaling;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(5 * s * roundness));
    canvas.drawRRect(
      shape.shift(Offset(0, s)),
      Paint()
        ..color = shade
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * s),
    );
    canvas.drawRRect(shape, Paint()..color = colors.background);
    if (tint != null) canvas.drawRRect(shape, Paint()..color = tint.withValues(alpha: 0.12));
    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = tint?.withValues(alpha: 0.5) ?? colors.foreground.withValues(alpha: 0.12),
    );
    var y = rect.top + 6 * s;
    canvas.save();
    canvas.clipRRect(shape);
    for (final (width, height, color) in lines) {
      _capsule(canvas, Offset(rect.left + 6 * s, y), width, height * s, color);
      y += (height + 4) * s;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NewTileSketch oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.colors != colors ||
      oldDelegate.scaling != scaling ||
      oldDelegate.roundness != roundness ||
      oldDelegate.shade != shade;
}
