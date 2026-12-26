// Layout rules a screen keeps, checked instead of a design's numbers (internal 1024): a margin
// of 16 or a bar of 218 × 60.5 is a look, and looks are judged by eye on a phone. A
// test checks what must hold whatever the look: on the screen, clear of what it mustn't cover,
// big enough to hit, the page keeping room under a bar.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The view's size in points.
Size screenOf(WidgetTester tester) => tester.view.physicalSize / tester.view.devicePixelRatio;

/// [finder] wholly on the screen.
void expectOnScreen(WidgetTester tester, Finder finder, {String? reason}) {
  final rect = tester.getRect(finder), screen = Offset.zero & screenOf(tester);
  expect(screen.intersect(rect), rectMoreOrLessEquals(rect, epsilon: 0.5), reason: reason ?? 'on the screen');
}

/// [finder] at the screen's bottom, on it: in the bottom inset when there is one ([inset], the
/// home indicator's: as low as iOS's floating bars), else nearer the edge than half its height.
void expectAtBottom(WidgetTester tester, Finder finder, {double inset = 0}) {
  expectOnScreen(tester, finder);
  final rect = tester.getRect(finder), under = screenOf(tester).height - rect.bottom;
  expect(under, lessThan(inset > 0 ? inset : rect.height / 2), reason: 'at the bottom: $under under it');
}

/// [finder] at the screen's left, past [start] (a safe area): nearer it than half its height.
void expectAtLeft(WidgetTester tester, Finder finder, {double start = 0}) {
  final rect = tester.getRect(finder);
  expect(rect.left - start, inInclusiveRange(0, rect.height / 2), reason: 'at the left: ${rect.left}');
}

/// The page under [page] keeps room for the bar [bar] floating over its bottom: its last line can
/// scroll clear of it.
void expectRoomUnder(WidgetTester tester, Finder page, Finder bar) {
  final room = MediaQuery.paddingOf(tester.element(page)).bottom;
  expect(
    room,
    greaterThanOrEqualTo(screenOf(tester).height - tester.getRect(bar).top),
    reason: 'room for the bar',
  );
}

/// [a] and [b] don't overlap.
void expectClear(WidgetTester tester, Finder a, Finder b, {String? reason}) {
  final ra = tester.getRect(a), rb = tester.getRect(b);
  final overlap = ra.intersect(rb);
  expect(overlap.width <= 0.5 || overlap.height <= 0.5, isTrue, reason: reason ?? '$ra over $rb');
}

/// At least 44 × 44 points: big enough to hit (Apple's least).
void expectHittable(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width >= 44 && size.height >= 44, isTrue, reason: '$size: too small to hit');
}
