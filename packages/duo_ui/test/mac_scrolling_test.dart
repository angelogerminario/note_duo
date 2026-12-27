// The Mac's scrolling (internal 1963): the same swipe always goes as far, however its events come and
// however many went before; the top holds a fast list as the bottom does; a mouse wheel and the other
// platforms are as Flutter has them.
import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _at = Offset(200, 300);

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<ScrollController> pump(WidgetTester tester, TargetPlatform platform, {double from = 50000}) async {
    debugDefaultTargetPlatformOverride = platform;
    final controller = ScrollController(initialScrollOffset: from);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ScrollConfiguration(
          behavior: const AppScrollBehavior().copyWith(scrollbars: false),
          child: SingleChildScrollView(
            controller: controller,
            child: const SizedBox(height: 100000, width: 800),
          ),
        ),
      ),
    );
    return controller;
  }

  /// Ten events up the trackpad, [gaps] µs apart; the offsets of [frames] frames after it.
  Future<List<double>> swipe(
    WidgetTester tester,
    ScrollController list, {
    List<int> gaps = const [8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000],
    double step = -30,
    int frames = 300,
  }) async {
    final fingers = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    var time = Duration.zero;
    await fingers.panZoomStart(_at, timeStamp: time);
    for (final (i, gap) in gaps.indexed) {
      time += Duration(microseconds: gap);
      await fingers.panZoomUpdate(_at, pan: Offset(0, step * (i + 1)), timeStamp: time);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await fingers.panZoomEnd(timeStamp: time);
    final offsets = <double>[];
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      offsets.add(list.offset);
    }
    return offsets;
  }

  testWidgets('events that come late change nothing', (tester) async {
    final list = await pump(tester, TargetPlatform.macOS);
    await swipe(tester, list);
    final evenly = list.offset - 50000;
    expect(evenly, greaterThan(400));
    for (final gaps in [
      [8000, 8000, 8000, 8000, 8000, 8000, 8000, 15800, 200, 8000],
      [8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000, 15900, 100],
      [8000, 8000, 8000, 8000, 8000, 8000, 23800, 100, 100, 8000],
    ]) {
      list.jumpTo(50000);
      await swipe(tester, list, gaps: gaps);
      expect(list.offset - 50000, closeTo(evenly, evenly * 0.05), reason: '$gaps');
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('swipe after swipe, each as fast as the fingers', (tester) async {
    final list = await pump(tester, TargetPlatform.macOS, from: 20000);
    for (var i = 0; i < 6; i++) {
      final offsets = await swipe(tester, list, frames: 12);
      for (var k = 1; k < offsets.length; k++) {
        expect(offsets[k] - offsets[k - 1], inInclusiveRange(0, 31), reason: 'swipe $i, frame $k');
      }
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a fast swipe runs over the top no further than over the bottom', (tester) async {
    final list = await pump(tester, TargetPlatform.macOS);
    final end = list.position.maxScrollExtent;
    list.jumpTo(end - 3000);
    final bottom = (await swipe(tester, list, step: -120)).reduce(math.max) - end;
    list.jumpTo(3000);
    final top = -(await swipe(tester, list, step: 120)).reduce(math.min);
    expect(bottom, greaterThan(5));
    expect(top, closeTo(bottom, 1));
    expect(list.offset, 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a mouse wheel moves a list by its step', (tester) async {
    final list = await pump(tester, TargetPlatform.macOS);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(_at);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(list.offset, 50040);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('${platform.name}: Flutter’s own', (tester) async {
      await pump(tester, platform);
      final context = tester.element(find.byType(SingleChildScrollView));
      const ours = AppScrollBehavior(), flutters = ScrollBehavior();
      expect(ours.getScrollPhysics(context), same(flutters.getScrollPhysics(context)));
      const event = PointerDownEvent();
      expect(
        ours.velocityTrackerBuilder(context)(event).runtimeType,
        flutters.velocityTrackerBuilder(context)(event).runtimeType,
      );
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
