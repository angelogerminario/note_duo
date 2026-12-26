import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// The welcome's picture: a note with the cat looking over it, a canvas and a calendar behind, on the
/// accent's tint. The cat climbs up once as it opens; its [eyes] say where one is.
class WelcomeScene extends StatelessWidget {
  const WelcomeScene({super.key, this.eyes = CatEyes.open});

  final CatEyes eyes;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final dark = colors.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: ColoredBox(
        color: Color.alphaBlend(colors.primary.withValues(alpha: dark ? 0.16 : 0.12), colors.background),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: context.motion(const Duration(milliseconds: 700)),
          builder: (context, t, _) => CustomPaint(
            size: Size.infinite,
            painter: _ScenePainter(colors, eyes, t, dark: dark),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.colors, this.eyes, this.risen, {required this.dark});

  final FColors colors;
  final CatEyes eyes;

  /// How far the cat has climbed, 0–1.
  final double risen;
  final bool dark;

  /// The drawing's own size; it is scaled to the room there is.
  static const _size = Size(340, 270);

  /// The least room round it.
  static const _margin = 20.0;

  static const _note = Rect.fromLTWH(75, 118, 190, 140);
  static const _catWidth = 124.0;

  Paint _fill(Color color) => Paint()..color = color;

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      (size.width - _margin * 2) / _size.width,
      math.min((size.height - _margin * 2) / _size.height, 1.55),
    );
    if (scale <= 0) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate((size.width - _size.width * scale) / 2, (size.height - _size.height * scale) / 2)
      ..scale(scale);
    _turned(canvas, const Rect.fromLTWH(8, 74, 128, 104), -0.15, _canvasCard);
    _turned(canvas, const Rect.fromLTWH(206, 70, 124, 108), 0.13, _calendarCard);
    _cat(canvas);
    _noteCard(canvas);
    _paws(canvas);
    canvas.restore();
  }

  void _turned(Canvas canvas, Rect card, double angle, void Function(Canvas, Rect) draw) {
    canvas
      ..save()
      ..translate(card.center.dx, card.center.dy)
      ..rotate(angle);
    final own = Rect.fromCenter(center: Offset.zero, width: card.width, height: card.height);
    _card(canvas, own);
    draw(canvas, own);
    canvas.restore();
  }

  /// A sheet of paper: a soft shadow under it, a hairline round it.
  void _card(Canvas canvas, Rect rect) {
    final sheet = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas
      ..drawRRect(
        sheet.shift(const Offset(0, 5)),
        _fill(const Color(0xFF000000).withValues(alpha: dark ? 0.3 : 0.1))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      )
      ..drawRRect(sheet, _fill(dark ? Color.lerp(colors.background, colors.foreground, 0.07)! : colors.card))
      ..drawRRect(sheet, _stroke(colors.foreground.withValues(alpha: 0.09), 1));
  }

  Color get _soft => colors.primary.withValues(alpha: 0.28);
  Color get _words => colors.foreground.withValues(alpha: 0.2);

  void _canvasCard(Canvas canvas, Rect card) {
    final a = Rect.fromLTWH(card.left + 14, card.top + 16, 42, 28);
    final b = Rect.fromLTWH(card.left + 14, card.bottom - 40, 34, 24);
    canvas
      ..drawPath(
        Path()
          ..moveTo(a.center.dx, a.bottom)
          ..lineTo(b.center.dx, b.top),
        _stroke(_words, 2),
      )
      ..drawRRect(RRect.fromRectAndRadius(a, const Radius.circular(6)), _fill(_soft))
      ..drawRRect(RRect.fromRectAndRadius(b, const Radius.circular(6)), _stroke(colors.primary, 2));
  }

  void _calendarCard(Canvas canvas, Rect card) {
    const across = 5, step = 19.0;
    for (var row = 0; row < 4; row++) {
      for (var column = 0; column < across; column++) {
        final at = Offset(card.right - 22 - (across - 1 - column) * step, card.top + 22 + row * step);
        final today = row == 1 && column == 3;
        canvas.drawCircle(at, today ? 8 : 3.5, _fill(today ? colors.primary : _words));
      }
    }
  }

  void _cat(Canvas canvas) {
    const height = _catWidth * Cat.aspect;
    final up = Motion.spring.transform(risen);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, -_size.height, _size.width, _note.top + 14))
      ..translate(_note.center.dx - _catWidth / 2, _note.top + 14 - height * 0.92 * up);
    CatPainter(eyes, colors.primary).paint(canvas, const Size(_catWidth, height));
    canvas.restore();
  }

  void _noteCard(Canvas canvas) {
    _card(canvas, _note);
    void line(double y, double width, Color color, {double x = 20, double thick = 6}) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_note.left + x, _note.top + y, width, thick),
        Radius.circular(thick / 2),
      ),
      _fill(color),
    );
    line(30, 84, colors.foreground.withValues(alpha: 0.75), thick: 9);
    line(52, 148, _words);
    line(65, 112, _words);
    for (final (y, width, done) in const [(86.0, 78.0, true), (107.0, 96.0, false)]) {
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(_note.left + 20, _note.top + y, 14, 14),
        const Radius.circular(4),
      );
      if (done) {
        canvas
          ..drawRRect(box, _fill(colors.primary))
          ..drawPath(
            Path()
              ..moveTo(box.left + 3.6, box.top + 7.2)
              ..lineTo(box.left + 6.2, box.top + 9.8)
              ..lineTo(box.left + 10.6, box.top + 4.6),
            _stroke(colors.primaryForeground, 1.8)..strokeJoin = StrokeJoin.round,
          );
      } else {
        canvas.drawRRect(box.deflate(0.75), _stroke(colors.foreground.withValues(alpha: 0.35), 1.5));
      }
      line(y + 4, width, _words, x: 42);
    }
  }

  /// Its paws over the note's edge, once it is up.
  void _paws(Canvas canvas) {
    final up = ((risen - 0.35) / 0.4).clamp(0.0, 1.0);
    if (up == 0) return;
    for (final x in const [-42.0, 42.0]) {
      final paw = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(_note.center.dx + x, _note.top + 2), width: 30, height: 20 * up),
        const Radius.circular(10),
      );
      canvas
        ..drawRRect(paw, _fill(colors.primary))
        ..drawRRect(paw, _stroke(dark ? colors.background : colors.card, 2.5));
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.colors != colors || old.eyes != eyes || old.risen != risen || old.dark != dark;
}
