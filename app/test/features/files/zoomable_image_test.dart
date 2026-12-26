// A picture to look at, as Photos keeps one: the clamp that keeps it centred or its edges at
// the viewport's, a double tap zooming in around the tap and back out (at once with Reduce
// Motion), and a new size fitting it again.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/files/zoomable_image.dart';

Matrix4 _at(double scale, double x, double y) =>
    Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(x, y, 0);

({double scale, double x, double y}) _parts(Matrix4 m) =>
    (scale: m.getMaxScaleOnAxis(), x: m.getTranslation().x, y: m.getTranslation().y);

void main() {
  // A 200×100 picture in the middle of a 400×400 viewport.
  final content = Rect.fromCenter(center: const Offset(200, 200), width: 200, height: 100);
  const viewport = Size(400, 400);

  group('clampedTransform', () {
    test('at its fitted size it stays in the middle', () {
      expect(_parts(clampedTransform(_at(1, 30, -40), content, viewport)), (scale: 1.0, x: 0.0, y: 0.0));
    });

    test('a side that fits the viewport sits in the middle', () {
      // At 2×: 400 wide (just fits) and 200 high, centred both ways.
      expect(_parts(clampedTransform(_at(2, 55, 10), content, viewport)), (scale: 2.0, x: -200.0, y: -200.0));
    });

    test('a side that overfills keeps its edges at or past the viewport’s', () {
      // At 4×: 800 wide, so x stays in [400 − 300·4, −100·4] = [−800, −400].
      expect(_parts(clampedTransform(_at(4, 0, 0), content, viewport)).x, -400);
      expect(_parts(clampedTransform(_at(4, -1000, 0), content, viewport)).x, -800);
      expect(_parts(clampedTransform(_at(4, -600, 0), content, viewport)).x, -600);
      // 400 high: just fits, centred.
      expect(_parts(clampedTransform(_at(4, -600, 0), content, viewport)).y, (400 - 400) / 2 - 150 * 4);
    });

    test('with room kept for bars it sits in the middle of the rest, and zoomed its edges stop there', () {
      const room = EdgeInsets.only(top: 20, bottom: 100);
      // In the middle of 20 to 300.
      final fitted = Rect.fromCenter(center: const Offset(200, 160), width: 200, height: 100);
      expect(_parts(clampedTransform(_at(1, 9, 9), fitted, viewport, room)), (scale: 1.0, x: 0.0, y: 0.0));
      // At 4×: 400 high in 280, from 110·4 to 210·4.
      expect(_parts(clampedTransform(_at(4, -400, 0), fitted, viewport, room)).y, 20 - 110 * 4);
      expect(_parts(clampedTransform(_at(4, -400, -2000), fitted, viewport, room)).y, 300 - 210 * 4);
    });
  });

  Future<void> pumpPicture(WidgetTester tester, {Size size = viewport, bool reduceMotion = false}) =>
      tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: size,
                child: const ZoomableImage(child: SizedBox(width: 200, height: 100)),
              ),
            ),
          ),
        ),
      );

  Matrix4 transformOf(WidgetTester tester) =>
      tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value;

  Future<void> doubleTapAt(WidgetTester tester, Offset p) async {
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(p);
    await tester.pump();
  }

  testWidgets('a double tap zooms in around the tap, another zooms back out', (tester) async {
    await pumpPicture(tester);
    await tester.pumpAndSettle();
    expect(transformOf(tester).getMaxScaleOnAxis(), 1);

    await doubleTapAt(tester, const Offset(180, 200));
    await tester.pumpAndSettle();
    final zoomed = _parts(transformOf(tester));
    expect(zoomed.scale, ZoomableImage.tapScale);
    // 500 wide around x = 180: 180·(1 − 2.5) = −270, inside [400 − 300·2.5, −100·2.5].
    expect(zoomed.x, closeTo(-270, 1e-6));
    // 250 high, under 400: centred.
    expect(zoomed.y, closeTo((400 - 250) / 2 - 150 * 2.5, 1e-6));

    await doubleTapAt(tester, const Offset(180, 200));
    await tester.pumpAndSettle();
    expect(_parts(transformOf(tester)), (scale: 1.0, x: 0.0, y: 0.0));

    // Near the picture's left edge: the edge stays at the viewport's (−100·2.5), no gap.
    await doubleTapAt(tester, const Offset(120, 200));
    await tester.pumpAndSettle();
    expect(_parts(transformOf(tester)).x, closeTo(-250, 1e-6));
  });

  testWidgets('with Reduce Motion the zoom jumps', (tester) async {
    await pumpPicture(tester, reduceMotion: true);
    await tester.pumpAndSettle();
    await doubleTapAt(tester, const Offset(200, 200));
    expect(transformOf(tester).getMaxScaleOnAxis(), ZoomableImage.tapScale);
    await tester.pumpAndSettle();
  });

  testWidgets('a new size fits it again', (tester) async {
    await pumpPicture(tester);
    await tester.pumpAndSettle();
    await doubleTapAt(tester, const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(transformOf(tester).getMaxScaleOnAxis(), ZoomableImage.tapScale);

    await pumpPicture(tester, size: const Size(300, 500));
    await tester.pumpAndSettle();
    expect(_parts(transformOf(tester)), (scale: 1.0, x: 0.0, y: 0.0));
  });
}
