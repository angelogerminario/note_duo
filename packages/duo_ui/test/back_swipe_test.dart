// Swiping a pushed screen away from anywhere on it (iOS): what the page holds keeps its own drags.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FAdaptiveScope, FPlatformVariant;

final _nav = GlobalKey<NavigatorState>();

Future<void> _open(WidgetTester tester, List<Widget> pages) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(800, 600)),
        child: FAdaptiveScope(
          platform: FPlatformVariant.iOS,
          child: Navigator(
            key: _nav,
            onGenerateRoute: (_) => screenRoute<void>(builder: (_) => const Center(child: Text('first'))),
          ),
        ),
      ),
    ),
  );
  for (final page in pages) {
    _nav.currentState!.push(screenRoute<void>(builder: (_) => page));
    await tester.pumpAndSettle();
  }
}

/// A finger from [from] by [by], slowly enough to be no flick.
Future<void> _drag(WidgetTester tester, Offset from, Offset by) async {
  await tester.timedDragFrom(from, by, const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  final iOS = TargetPlatformVariant.only(TargetPlatform.iOS);
  const middle = Offset(300, 300);

  testWidgets('from the middle: past half way it goes back, less and it stays', (tester) async {
    await _open(tester, [const Center(child: Text('second'))]);
    await _drag(tester, middle, const Offset(200, 0));
    expect(find.text('second'), findsOneWidget);
    await _drag(tester, middle, const Offset(-200, 0));
    expect(find.text('second'), findsOneWidget);
    await _drag(tester, middle, const Offset(480, 0));
    expect(find.text('second'), findsNothing);
    expect(find.text('first'), findsOneWidget);
    expect(_nav.currentState!.userGestureInProgress, isFalse);
    // The first screen has nothing behind it.
    await _drag(tester, middle, const Offset(480, 0));
    expect(find.text('first'), findsOneWidget);
  }, variant: iOS);

  testWidgets('a flick goes back', (tester) async {
    await _open(tester, [const Center(child: Text('second'))]);
    await tester.flingFrom(middle, const Offset(150, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
  }, variant: iOS);

  testWidgets('a list scrolls, a row scrolls sideways, a zoomed picture moves: no swipe back', (
    tester,
  ) async {
    final down = ScrollController(), across = ScrollController(initialScrollOffset: 700);
    final zoom = TransformationController(Matrix4.diagonal3Values(3, 3, 1)..setTranslationRaw(-900, -100, 0));
    addTearDown(down.dispose);
    addTearDown(across.dispose);
    addTearDown(zoom.dispose);
    await _open(tester, [
      ListView(
        controller: down,
        children: [
          SizedBox(
            height: 200,
            child: ListView(
              controller: across,
              scrollDirection: Axis.horizontal,
              children: const [SizedBox(width: 3000)],
            ),
          ),
          SizedBox(
            height: 200,
            child: InteractiveViewer(
              transformationController: zoom,
              child: const SizedBox.expand(child: ColoredBox(color: Color(0xFF336699))),
            ),
          ),
          const SizedBox(height: 2000, child: Text('second')),
        ],
      ),
    ]);
    final zoomed = zoom.value.getTranslation().x;
    await _drag(tester, const Offset(200, 100), const Offset(480, 0));
    expect(across.offset, lessThan(700));
    await _drag(tester, const Offset(200, 300), const Offset(480, 0));
    expect(zoom.value.getTranslation().x, greaterThan(zoomed));
    expect(find.text('second'), findsOneWidget);
    await _drag(tester, const Offset(300, 550), const Offset(100, -300));
    expect(down.offset, greaterThan(0));
    expect(find.text('second', skipOffstage: false), findsOneWidget);
  }, variant: iOS);

  testWidgets('a swipe while a page inside still leaves goes back once more, the screen around stays', (
    tester,
  ) async {
    final inner = GlobalKey<NavigatorState>();
    await _open(tester, [
      Navigator(
        key: inner,
        onGenerateRoute: (_) => screenRoute<void>(builder: (_) => const Center(child: Text('list'))),
      ),
    ]);
    for (final name in ['page', 'deeper']) {
      inner.currentState!.push(screenRoute<void>(builder: (_) => Center(child: Text(name))));
      await tester.pumpAndSettle();
    }
    inner.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.timedDragFrom(middle, const Offset(480, 0), const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('list'), findsOneWidget);
    // With no page left inside, the screen goes.
    await _drag(tester, middle, const Offset(480, 0));
    expect(find.text('first'), findsOneWidget);
  }, variant: iOS);

  testWidgets('Android: only its own', (tester) async {
    await _open(tester, [const Center(child: Text('second'))]);
    await _drag(tester, middle, const Offset(480, 0));
    expect(find.text('second'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
