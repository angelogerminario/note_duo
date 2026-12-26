import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _shot = Key('shot');

/// A box that counts how often it is painted: blue, or red once [red].
class _Counted extends LeafRenderObjectWidget {
  const _Counted({this.red = false});

  final bool red;

  @override
  _RenderCounted createRenderObject(BuildContext context) => _RenderCounted(red);

  @override
  void updateRenderObject(BuildContext context, _RenderCounted renderObject) => renderObject.red = red;
}

class _RenderCounted extends RenderBox {
  _RenderCounted(this._red);

  static int paints = 0;

  bool _red;
  set red(bool value) {
    if (value == _red) return;
    _red = value;
    markNeedsPaint();
  }

  @override
  void performLayout() => size = constraints.constrain(const Size(200, 100));

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    paints++;
    final paint = Paint()..color = _red ? const Color(0xffff0000) : const Color(0xff0000ff);
    context.canvas
      ..drawRRect(RRect.fromRectAndRadius(offset & size, const Radius.circular(16)), paint)
      ..drawRect(
        Rect.fromLTWH(offset.dx + 20, offset.dy + 30, 60, 12),
        Paint()..color = const Color(0xffffffff),
      );
  }
}

/// The scene: [piece] (a [MorphEntrance] around the counted box, by default) in a boundary.
Widget _scene(Animation<double> animation, {bool leaving = false, bool red = false, Widget? piece}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: _shot,
          child: Padding(
            padding: const EdgeInsets.all(30),
            child:
                piece ??
                MorphEntrance(
                  animation: animation,
                  leaving: leaving,
                  scaleFrom: 0.5,
                  child: Semantics(
                    label: 'piece',
                    child: _Counted(red: red),
                  ),
                ),
          ),
        ),
      ),
    );

RenderMorphLook _look(WidgetTester tester) => tester.renderObject(find.byType(MorphLook));

/// The pixels of the scene as drawn now (RGBA).
Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData();
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
}

void main() {
  setUp(() => _RenderCounted.paints = 0);

  testWidgets('while it moves, its piece is painted once, not every frame', (tester) async {
    final controller = AnimationController(vsync: tester, duration: const Duration(milliseconds: 400));
    addTearDown(controller.dispose);
    await tester.pumpWidget(_scene(controller));
    controller.forward();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_look(tester).look.opacity, inExclusiveRange(0, 1), reason: 'still on its way in');
    expect(_look(tester).isRepaintBoundary, isTrue, reason: 'a layer of its own while it moves');
    // Once as it starts, once more when its blur goes (near the end): never per frame.
    expect(_RenderCounted.paints, 1, reason: 'once, as it starts');

    await tester.pumpAndSettle();
    expect(_RenderCounted.paints, lessThanOrEqualTo(3), reason: 'at most twice more');
    expect(_look(tester).isRepaintBoundary, isFalse, reason: 'no layer of its own at rest');
    expect(tester.layers.whereType<OpacityLayer>(), isEmpty);
    expect(tester.layers.whereType<ImageFilterLayer>(), isEmpty);
  });

  testWidgets('what changes while it moves shows at once', (tester) async {
    final controller = AnimationController(vsync: tester, value: 0.6);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_scene(controller));
    final blue = await _pixels(tester);
    await tester.pumpWidget(_scene(controller, red: true));
    final red = await _pixels(tester);
    // A point in the box, 180 along and 80 down, three pixels each (the scene is 260 × 160, the box 30 in): blue first, then red.
    const at = (80 * 3 * 260 * 3 + 180 * 3) * 4;
    expect(blue[at + 2], greaterThan(blue[at]));
    expect(red[at], greaterThan(red[at + 2]));
    expect(_RenderCounted.paints, 2);
  });

  testWidgets('gone, it paints nothing and is left out of semantics; shown, it is as it is', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = AnimationController(vsync: tester);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_scene(controller));
    expect(_RenderCounted.paints, 0);
    expect((await _pixels(tester)).every((b) => b == 0), isTrue, reason: 'nothing drawn');
    expect(find.bySemanticsLabel('piece'), findsNothing);
    controller.value = 0.5;
    await tester.pump();
    expect(find.bySemanticsLabel('piece'), findsOneWidget, reason: 'there while it comes');
    controller.value = 1;
    await tester.pump();
    expect(_RenderCounted.paints, 2);
    expect(_look(tester).isRepaintBoundary, isFalse);
    semantics.dispose();
  });

  testWidgets('taps follow its size on the way', (tester) async {
    final controller = AnimationController(vsync: tester, value: 0.5);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_scene(controller, leaving: true));
    final box = tester.getRect(find.byType(_Counted));
    final scale = _look(tester).look.scale;
    expect(scale, lessThan(0.8));
    bool hits(Offset at) => tester.hitTestOnBinding(at).path.any((entry) => entry.target is _RenderCounted);
    expect(hits(box.center), isTrue);
    expect(box.width, closeTo(200 * scale, 0.01), reason: 'measured as drawn');
    expect(hits(box.topLeft - const Offset(4, 0)), isFalse);
  });

  testWidgets('it looks as an Opacity over a Transform over a blur, coming in and going', (tester) async {
    final controller = AnimationController(vsync: tester);
    addTearDown(controller.dispose);
    for (final (value, leaving) in [(0.25, false), (0.6, false), (0.9, false), (0.5, true), (0.15, true)]) {
      controller.value = value;
      await tester.pumpWidget(_scene(controller, leaving: leaving));
      final look = _look(tester).look;
      final drawn = await _pixels(tester);
      await tester.pumpWidget(
        _scene(
          controller,
          piece: Opacity(
            opacity: look.opacity,
            child: Transform.scale(
              scale: look.scale,
              child: ImageFiltered(
                enabled: look.sigma > 0,
                imageFilter: ImageFilter.blur(sigmaX: look.sigma, sigmaY: look.sigma),
                child: const _Counted(),
              ),
            ),
          ),
        ),
      );
      final widgets = await _pixels(tester);
      expect(drawn, widgets, reason: 'at $value${leaving ? ', going' : ''}');
    }
  });

  testWidgets('made while it moves, then still before it is first painted, it paints plainly', (
    tester,
  ) async {
    // A tree row built as its folder opens (scrolled into view), whose motion ends before its
    // first frame: Flutter took it for a repaint boundary painted before, without its layer.
    final motion = AnimationController(vsync: tester, value: 0.5);
    addTearDown(motion.dispose);
    await tester.pumpWidget(
      Center(
        child: MorphEntrance(
          animation: motion,
          child: LayoutBuilder(
            builder: (context, constraints) {
              motion.value = 1; // still, as it lays out
              return const SizedBox.square(dimension: 40, child: _Counted());
            },
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(_Counted), findsOneWidget);
  });
}
