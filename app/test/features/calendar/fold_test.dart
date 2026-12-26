// The fold between the strip of days and the month, in the app, on Friday 27 November 2026: a pull, the
// month over the view, a tile growing into its cell, swipes, the strip's free scroll, Week's columns
// under it. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/day_tile.dart';
import 'package:note_duo/features/calendar/time_grid.dart';
import 'package:planner/planner.dart';

import 'fold_geometry_test.dart' show phoneSpec;
import 'support.dart';

/// A drag of [dy] on the strip (or the month), held still before the release (no fling).
Future<void> pull(WidgetTester tester, double dy, {String on = 'fold-box'}) async {
  final gesture = await tester.startGesture(tester.getCenter(key(on)));
  for (var i = 1; i <= 6; i++) {
    await gesture.moveBy(Offset(0, dy / 6));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await gesture.up();
  await frames(tester, 50);
}

/// A slow drag of the strip [dx] to the left, held still before the release (no fling).
Future<void> scrollStrip(WidgetTester tester, double dx) async {
  final gesture = await tester.startGesture(tester.getCenter(key('fold-strip')));
  await gesture.moveBy(const Offset(-20, 0));
  await tester.pump(const Duration(milliseconds: 16));
  for (var i = 1; i <= 6; i++) {
    await gesture.moveBy(Offset(-dx / 6, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await gesture.up();
  await frames(tester, 50);
}

/// [d]'s tile (the strip's, the month's or the moving grid's).
Finder tileOf(DateTime d) => find.byWidgetPredicate((w) => w is DayTile && sameDay(w.day, d));

Rect boxRect(WidgetTester tester) => tester.getRect(key('fold-box'));

void main() {
  setUpAll(loadFonts);

  testWidgets('a pull follows the finger; past half it rests on the month, a push folds it', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    final strip = boxRect(tester).height;
    final gesture = await tester.startGesture(tester.getCenter(key('fold-strip')));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Under the finger, less its first move (the drag starts past the slop).
    expect(boxRect(tester).height, inInclusiveRange(strip + 150 - 25.5, strip + 150 + 0.5));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await frames(tester, 50);
    expect(state.fold, Fold.strip, reason: 'not half way');
    expect(boxRect(tester).height, closeTo(strip, 0.5));
    await pull(tester, 500);
    expect(state.fold, Fold.full);
    expect(state.view, CalView.month);
    expect(key('fold-month'), findsOneWidget);
    await pull(tester, -500);
    expect(state.fold, Fold.strip);
    expect(key('fold-strip'), findsOneWidget);
  });

  testWidgets('the month unfolds over the view, which dims and steps back; folded, it is as before', (
    tester,
  ) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    final view = tester.getRect(key('agenda-days'));
    final gesture = await tester.startGesture(tester.getCenter(key('fold-strip')));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final under = tester.getRect(key('agenda-days'));
    expect(under.top, closeTo(view.top, 0.5), reason: 'covered, not pushed down');
    expect(under.width, lessThan(view.width - 4), reason: 'it steps back');
    expect(boxRect(tester).bottom, greaterThan(view.top + 100), reason: 'the month over it');
    await gesture.up();
    await frames(tester, 50);
    expect(state.fold, Fold.strip);
    expect(tester.getRect(key('agenda-days')), view);
  });

  testWidgets('the open month: its days about square, the view under it in sight; a tap there folds it', (
    tester,
  ) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    await tester.tap(key('month-toggle'));
    await frames(tester, 60);
    expect(state.fold, Fold.full);
    final cell = tester.getRect(key('pill-day-11-27'));
    expect(cell.height / cell.width, inInclusiveRange(0.8, 1.25), reason: 'about square');
    // The view under it stays drawn below the month (it went once the motion ended).
    final box = boxRect(tester), screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(box.bottom, lessThan(screen.height - 200), reason: 'room under the month');
    expect(key('agenda-days'), findsOneWidget);
    expect(tester.getRect(key('agenda-days')).bottom, greaterThan(box.bottom + 100));
    await tester.tapAt(Offset(screen.width / 2, box.bottom + 120));
    await frames(tester, 60);
    expect(state.fold, Fold.strip);
  });

  testWidgets("a day's tile grows from the strip into its cell, its dots into its pills", (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    // The days of its week in view (Friday in the middle: Tuesday to Sunday).
    final week = [for (var i = 1; i < 7; i++) addDays(DateTime(2026, 11, 23), i)];
    final busy = week.firstWhere((d) => tileItemsCount(state, d) >= 2);
    final before = tester.getRect(tileOf(busy));
    final dots = tester.getRect(find.descendant(of: tileOf(busy), matching: find.byType(MorphPill)).first);
    expect(dots.size, const Size(5, 5), reason: 'folded, a dot');
    await tester.tap(key('month-toggle'));
    await tester.pump();
    expect(
      tester.getRect(tileOf(busy)),
      rectMoreOrLessEquals(before, epsilon: 0.5),
      reason: 'it starts there',
    );
    await frames(tester, 8);
    final mid = tester.getRect(tileOf(busy));
    expect(mid.height, greaterThanOrEqualTo(before.height - 0.5), reason: 'never shorter than in the strip');
    expect(mid.top, greaterThan(before.top + 4), reason: 'its week moves down to its place');
    await frames(tester, 60);
    expect(state.fold, Fold.full);
    final cell = tester.getRect(key('pill-day-${busy.month}-${busy.day}'));
    final box = boxRect(tester), header = 24.0, edge = phoneSpec.monthEdge, gap = phoneSpec.monthGap;
    final w = (box.width - 2 * edge) / 7, h = (box.height - header) / 6;
    expect(
      cell,
      rectMoreOrLessEquals(
        Rect.fromLTWH(
          box.left + edge + (busy.weekday - 1) * w + gap / 2,
          box.top + header + 4 * h + gap / 2,
          w - gap,
          h - gap,
        ),
        epsilon: 0.5,
      ),
    );
    final pill = tester.getRect(find.descendant(of: tileOf(busy), matching: find.byType(MorphPill)).first);
    expect(
      pill.width,
      closeTo(cell.width - 2 * phoneSpec.pillInset, 0.5),
      reason: 'the dot is its first pill',
    );
    expect(pill.height, phoneSpec.pill);
  });

  testWidgets('a swipe of the month turns it without picking a day; Today brings it back', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    state.showView(CalView.month, wide: false);
    await frames(tester, 50);
    await tester.fling(key('fold-month'), const Offset(-250, 0), 1200);
    await frames(tester, 70);
    expect(state.month, DateTime(2026, 12));
    expect(state.day, DateTime(2026, 11, 27), reason: 'nothing picked');
    // "Dec 2026" where the test font's long name doesn't fit.
    expect(find.textContaining(RegExp(r'^Dec(ember)? 2026$')), findsOneWidget);
    expect(key('pill-day-12-31').hitTestable(), findsOneWidget);
    await tester.tap(key('today'));
    await frames(tester, 50);
    expect(state.month, DateTime(2026, 11));
    expect(key('pill-day-11-27').hitTestable(), findsOneWidget);
  });

  testWidgets('a finger put down stops the gliding week: it rests on the nearest day', (tester) async {
    await pumpCalendar(tester, at: busyDay, size: wide);
    final state = calState(tester);
    await frames(tester, 50);
    final page = tester.getCenter(key('view-week'));
    double first() => state.week.first.value!;
    await tester.flingFrom(page, const Offset(-150, 0), 1500);
    await frames(tester, 3);
    final gliding = first();
    await frames(tester, 1);
    expect(first(), isNot(gliding), reason: 'it glides');
    final held = first();
    final finger = await tester.startGesture(page);
    await frames(tester, 2);
    expect(first(), closeTo(held, 0.05), reason: 'stopped as it is touched');
    await finger.up();
    await frames(tester, 50);
    expect(first(), closeTo(held.roundToDouble(), 0.01), reason: 'the day nearest to where it was stopped');
  });

  testWidgets(
    "folding a month swiped to: its first day (today when there) in the strip's middle, nothing picked",
    (tester) async {
      await pumpCalendar(tester, at: busyDay);
      final state = calState(tester);
      state.showView(CalView.month, wide: false);
      await frames(tester, 50);
      await tester.fling(key('fold-month'), const Offset(-250, 0), 1200);
      await frames(tester, 70);
      await tester.tap(key('month-toggle'));
      await frames(tester, 60);
      expect(state.fold, Fold.strip);
      expect(state.day, DateTime(2026, 11, 27), reason: 'nothing picked');
      expect(
        tester.getRect(tileOf(DateTime(2026, 12, 1))).center.dx,
        closeTo(boxRect(tester).center.dx, 0.5),
      );
    },
  );

  testWidgets('the strip: the picked day in its middle; it scrolls freely, picking nothing; a tap picks', (
    tester,
  ) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    Rect at(int month, int day) => tester.getRect(tileOf(DateTime(2026, month, day)));
    final box = boxRect(tester), middle = box.center.dx;
    final friday = at(11, 27), column = friday.width + phoneSpec.stripGap;
    expect(friday.center.dx, closeTo(middle, 0.5), reason: 'the picked day in the middle');
    await scrollStrip(tester, 3 * column);
    expect(state.day, DateTime(2026, 11, 27), reason: 'nothing picked');
    // Where the finger left it, a day at a time.
    expect(at(11, 27).center.dx, closeTo(middle - 3 * column, 0.5));
    // A tap picks the day and brings it to the middle.
    await press(tester, key('strip-day-12-2'));
    expect(state.day, DateTime(2026, 12, 2));
    await frames(tester, 40);
    expect(at(12, 2).center.dx, closeTo(middle, 0.5));
    // A day cut by the edge too.
    await scrollStrip(tester, column / 2);
    await press(tester, key('strip-day-12-5'));
    await frames(tester, 40);
    expect(at(12, 5).center.dx, closeTo(middle, 0.5));
  });

  testWidgets('a pull from a scrolled strip: the month slides onto its columns with it', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    Rect at(int month, int day) => tester.getRect(tileOf(DateTime(2026, month, day)));
    final column = at(11, 27).width + phoneSpec.stripGap;
    // Thursday first: the next week's Monday in the line too.
    await scrollStrip(tester, 2 * column);
    final thursday = at(11, 26), monday = at(11, 30);
    expect(monday.top, closeTo(thursday.top, 0.5));
    expect(monday.left, closeTo(thursday.left + 4 * column, 0.5));
    // Half open: every day between its place in the strip and its cell, the row before as far.
    final gesture = await tester.startGesture(tester.getCenter(key('fold-box')));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final half = (thu: at(11, 26), before: at(11, 19), mon: at(11, 30));
    await gesture.moveBy(const Offset(0, 600));
    await tester.pump(const Duration(milliseconds: 16));
    final open = (thu: at(11, 26), before: at(11, 19), mon: at(11, 30));
    expect(half.thu.left, inExclusiveRange(thursday.left, open.thu.left), reason: 'Thursday to its column');
    expect(half.before.left, closeTo(half.thu.left, 0.5), reason: 'the row before as far along');
    expect(half.mon.top, closeTo(half.thu.top, 0.5), reason: "Monday still at its row's end");
    expect(half.mon.left, greaterThan(half.thu.left));
    expect(open.mon.left, lessThan(open.thu.left), reason: "open, at the next row's start");
    expect(open.mon.top, greaterThan(open.thu.bottom));
    // Back: the strip where it was.
    await gesture.moveBy(const Offset(0, -800));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up();
    await frames(tester, 50);
    expect(state.fold, Fold.strip);
    expect(at(11, 26).left, closeTo(thursday.left, 0.5), reason: 'where it was');
    await pull(tester, 500);
    expect(state.fold, Fold.full);
    expect(state.month, DateTime(2026, 11));
    expect(state.day, DateTime(2026, 11, 27));
  });

  testWidgets('a day picked far away brings its week, then its month', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    state.selectDay(DateTime(2027, 3, 10));
    await frames(tester, 50);
    expect(key('strip-day-3-10').hitTestable(), findsOneWidget);
    state.showView(CalView.month, wide: false);
    await frames(tester, 50);
    expect(key('pill-day-3-10').hitTestable(), findsOneWidget);
    state.selectDay(DateTime(2026, 6, 2));
    await frames(tester, 50);
    expect(key('pill-day-6-2').hitTestable(), findsOneWidget);
  });

  testWidgets('with room: the tabs fold and unfold it; a day of the strip is picked', (tester) async {
    await pumpCalendar(tester, at: busyDay, size: wide, preferences: {'calendarView': 'schedule|month'});
    final state = calState(tester);
    expect(state.wideFold, Fold.full);
    await tap(tester, key('tab-week'));
    await frames(tester, 50);
    expect(state.wideFold, Fold.strip);
    await press(tester, key('strip-day-11-24'));
    expect(state.day, DateTime(2026, 11, 24));
    expect(state.wideFold, Fold.strip);
    await tap(tester, key('quick-close'));
    await closed(tester);
    await tap(tester, key('tab-month'));
    await frames(tester, 50);
    expect(state.wideFold, Fold.full);
    expect(state.wideView, CalView.month);
  });

  testWidgets("with room, over Week the strip's days stand over its columns, moving with them", (
    tester,
  ) async {
    await pumpCalendar(tester, at: busyDay, size: wide);
    final state = calState(tester);
    await frames(tester, 50);
    final box = boxRect(tester), column = (box.width - TimeGrid.gutter) / 7;
    double at(DateTime d) => tester.getRect(tileOf(d)).center.dx - box.left;
    DateTime first() => state.week.firstDay.value!;
    expect(first(), DateTime(2026, 11, 23), reason: 'its week, from Monday');
    expect(at(first()), closeTo(TimeGrid.gutter + column / 2, 0.5));
    // Today's column shaded, under its tile.
    final shade = tester.getRect(key('today-column'));
    expect(shade.center.dx, closeTo(tester.getRect(tileOf(DateTime(2026, 11, 27))).center.dx, 1));
    expect(shade.width, closeTo(column, 1));
    // A swipe on the columns glides on and rests on a day's edge; the strip follows, nothing
    // is picked.
    await tester.fling(key('view-week'), Offset(-2 * column, 0), 1500);
    await frames(tester, 90);
    expect(first().isAfter(DateTime(2026, 11, 24)), isTrue, reason: 'past two days: it glides');
    expect(at(first()), closeTo(TimeGrid.gutter + column / 2, 0.5), reason: 'on the columns');
    expect(state.day, DateTime(2026, 11, 27));
    // A drag on the strip moves the columns.
    final before = first();
    await scrollStrip(tester, -3 * column);
    await frames(tester, 90);
    expect(first().isBefore(before), isTrue);
    expect(at(first()), closeTo(TimeGrid.gutter + column / 2, 0.5));
    expect(state.day, DateTime(2026, 11, 27));
    // A day of them picked: they stay.
    final shown = first(), pick = addDays(shown, 2);
    await press(tester, key('strip-day-${pick.month}-${pick.day}'));
    expect(state.day, pick);
    expect(first(), shown);
    await tap(tester, key('quick-close'));
    await closed(tester);
    // Today, out of them, brings its week in.
    await tester.fling(key('view-week'), Offset(-4 * column, 0), 2500);
    await frames(tester, 90);
    await press(tester, key('today'));
    await frames(tester, 40);
    expect(state.day, DateTime(2026, 11, 27));
    expect(first(), DateTime(2026, 11, 23));
    expect(at(first()), closeTo(TimeGrid.gutter + column / 2, 0.5));
    // Held half a day back, Sunday half past the right edge: it fades as it goes; Saturday whole.
    double faded(DateTime d) =>
        tester.widget<Opacity>(find.ancestor(of: tileOf(d), matching: find.byType(Opacity)).first).opacity;
    final hold = await tester.startGesture(tester.getCenter(key('view-week')));
    await hold.moveBy(const Offset(20, 0));
    await hold.moveBy(Offset(column / 2 - 20, 0));
    await tester.pump();
    expect(faded(DateTime(2026, 11, 29)), inExclusiveRange(0.05, 0.6));
    expect(faded(DateTime(2026, 11, 28)), 1);
    await hold.up();
    await frames(tester, 40);
    expect(faded(addDays(first(), 6)), 1);
  });
}

/// [d]'s events and open to-dos (its tile's items).
int tileItemsCount(CalState state, DateTime d) =>
    state.on(d).length + state.tasksDue(d).where((t) => !t.isDone).length;
