import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// The app's cat (its icon's, `app/icon/NoteDuo.icon`), in one colour, its eyes cut out: they say how
/// things are, in an empty page's picture ([CatPicture]) and in a vault's.
enum CatEyes {
  /// As the icon's.
  open,

  /// Looking to the side.
  aside,

  /// Asleep.
  shut,

  /// Smiling.
  happy,

  /// Two crosses.
  crossed,
}

/// The cat, [size] wide and as tall as that makes it; nothing for a screen reader.
class Cat extends StatelessWidget {
  const Cat({
    super.key,
    required this.size,
    required this.color,
    this.eyes = CatEyes.open,
    this.look = 0,
    this.blink = 0,
  });

  final double size;
  final Color color;
  final CatEyes eyes;

  /// Where its eyes are turned: -1 left, 1 right.
  final double look;

  /// How far its open eyes are closed, up to 1.
  final double blink;

  /// Its height for a width of 1.
  static const aspect = _height / _width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size * aspect), painter: CatPainter(eyes, color, look, blink));
}

/// The cat across a box's width.
class CatPainter extends CustomPainter {
  const CatPainter(this.eyes, this.color, [this.look = 0, this.blink = 0]);

  final CatEyes eyes;
  final Color color;
  final double look, blink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _width)
      ..drawPath(
        look == 0 && blink == 0 ? _cats[eyes] ??= _cat(eyes) : _moving(eyes, look, blink),
        Paint()..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(CatPainter old) =>
      old.eyes != eyes || old.look != look || old.blink != blink || old.color != color;
}

/// The icon's drawing: 800 wide, from its ears' tips to its chin.
const _width = 800.0, _height = 723.5, _top = 39.6;

/// Each cat as it was first drawn.
final _cats = <CatEyes, Path>{};

Path _cat(CatEyes eyes) =>
    Path.combine(PathOperation.difference, _body(), _eyes(eyes)).shift(const Offset(0, -_top));

/// Drawn anew on each frame: eyes left out by the fill's rule, which costs less than cutting them.
Path _moving(CatEyes eyes, double look, double blink) => Path()
  ..fillType = PathFillType.evenOdd
  ..addPath(_whole, const Offset(0, -_top))
  ..addPath(_eyes(eyes, 1 - blink * 0.9), Offset(look * 84, -_top));

final _whole = _body();

/// The eyes; open ones [wide] of their height.
Path _eyes(CatEyes eyes, [double wide = 1]) {
  final path = Path();
  for (final x in const [253.9, 546.1]) {
    switch (eyes) {
      case CatEyes.open:
        path.addOval(_oval(x, 66, 96 * wide));
      case CatEyes.aside:
        path.addOval(_oval(x + 84, 66, 96));
      case CatEyes.crossed:
        path.addPath(_cross, Offset(x, 444));
      case CatEyes.shut:
        path.addPath(_lid(x), const Offset(0, 444));
      case CatEyes.happy:
        path.addPath(_lid(x), const Offset(0, 444), matrix4: _upsideDown.storage);
    }
  }
  return path;
}

Rect _oval(double x, double rx, double ry) =>
    Rect.fromCenter(center: Offset(x, 444), width: rx * 2, height: ry * 2);

/// An X round 0, 0: a plus, turned.
final _cross = () {
  const long = 122.0, half = 30.0;
  Path bar(double w, double h) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        const Radius.circular(half),
      ),
    );
  return Path.combine(
    PathOperation.union,
    bar(long * 2, half * 2),
    bar(half * 2, long * 2),
  ).transform(Matrix4.rotationZ(math.pi / 4).storage);
}();

final _upsideDown = Matrix4.diagonal3Values(1, -1, 1);

/// A lid under the middle of the eye at [x]: a thick arc with round ends.
Path _lid(double x) {
  const radius = 92.0, half = 24.0, from = math.pi * 0.14, sweep = math.pi * 0.72;
  final centre = Offset(x, -52);
  Offset at(double r, double angle) => centre + Offset.fromDirection(angle, r);
  const end = Radius.circular(half);
  return Path()
    ..moveTo(at(radius + half, from).dx, at(radius + half, from).dy)
    ..arcTo(Rect.fromCircle(center: centre, radius: radius + half), from, sweep, false)
    ..arcToPoint(at(radius - half, from + sweep), radius: end)
    ..arcTo(Rect.fromCircle(center: centre, radius: radius - half), from + sweep, -sweep, false)
    ..arcToPoint(at(radius + half, from), radius: end)
    ..close();
}

Path _body() => Path()
  ..moveTo(197.4, 715.8)
  ..cubicTo(256.6, 746, 323, 761.8, 389.5, 763.1)
  ..lineTo(400, 763.1)
  ..cubicTo(467.1, 763.1, 533.6, 748.7, 594.1, 719.7)
  ..cubicTo(649.3, 693.4, 699.3, 653.9, 736.2, 604.6)
  ..cubicTo(778.3, 548, 800, 480.2, 800, 409.8)
  ..lineTo(800, 80.2)
  ..cubicTo(800, 49.3, 769.1, 28.9, 740.8, 40.1)
  ..lineTo(590.8, 102.6)
  ..cubicTo(580.9, 106.5, 569.7, 107.2, 559.9, 103.3)
  ..cubicTo(511.2, 84.2, 457.2, 74.3, 400, 74.3)
  ..cubicTo(342.8, 74.3, 288.8, 84.8, 240.1, 103.3)
  ..cubicTo(230.3, 107.2, 219.1, 106.5, 209.2, 102.6)
  ..lineTo(59.2, 42.1)
  ..cubicTo(30.9, 30.2, 0, 51.3, 0, 82.2)
  ..lineTo(0, 418.4)
  ..cubicTo(0, 483.5, 21.1, 546.7, 58.6, 599.3)
  ..cubicTo(94.1, 648.7, 142.8, 688.1, 197.4, 715.8)
  ..close();

/// The cat in place of what a page would show (`EmptyPage`), faint in the accent.
class CatPicture extends StatelessWidget {
  const CatPicture(this.eyes, {super.key});

  final CatEyes eyes;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Cat(
      size: 58 * context.tokens.scaling,
      color: Color.alphaBlend(colors.primary.withValues(alpha: 0.24), colors.background),
      eyes: eyes,
    );
  }
}
