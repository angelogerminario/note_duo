// Schedule in the app, on Friday 27 November 2026: each day's to-dos over its events, an
// endless scroll picking the day on top, a day far away brought to the top. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:note_duo/features/calendar/schedule_day.dart';
import 'package:planner/planner.dart';

import 'support.dart';

/// Drags Schedule by [dy] [times] times, a finger's way (each held still: no fling).
Future<void> scroll(WidgetTester tester, double dy, {int times = 1}) async {
  for (var i = 0; i < times; i++) {
    await tester.drag(key('agenda-days'), Offset(0, dy));
    await frames(tester, 10);
  }
  await frames(tester, 40);
}

void main() {
  setUpAll(loadFonts);

  testWidgets(
    "each day: its to-dos on top, today's from the days gone first and expired; a line between days",
    (tester) async {
      await pumpCalendar(tester, at: busyDay);
      final today = find.ancestor(of: key('schedule-today'), matching: find.byType(ScheduleDay));
      Rect inToday(String k) => tester.getRect(find.descendant(of: today, matching: key(k)));
      final todo = inToday('todo-11-27');
      expect(todo.bottom, lessThan(inToday('event-Standup').top), reason: 'the to-dos over the events');
      final bank = inToday('todo-Call the bank about the new card');
      final landlord = inToday('todo-Answer the landlord');
      expect(bank.top, lessThan(landlord.top), reason: 'due Wednesday, before what is due today');
      expect(
        find.descendant(of: key('todo-Call the bank about the new card'), matching: find.text('25 Nov')),
        findsOneWidget,
        reason: 'its day, as the To-do screen says it (internal 1164)',
      );
      final top = tester.getRect(key('schedule-today')).top;
      final next = tester.getRect(key('schedule-date-11-28')).top;
      final lines = [
        for (final e in find.byType(FDivider).evaluate())
          if (tester.getRect(find.byWidget(e.widget)).top case final y when y > top && y < next) y,
      ];
      expect(lines, hasLength(1), reason: 'one line between Friday and Saturday');
    },
  );

  testWidgets('opened on a Sunday, the day on top once the week before it is read', (tester) async {
    await pumpCalendar(tester, at: DateTime(2026, 11, 29, 10));
    final top = tester.getTopLeft(key('agenda-days')).dy;
    expect(tester.getTopLeft(key('schedule-today')).dy, inInclusiveRange(top, top + 60));
  });

  testWidgets('Schedule scrolls on past eight weeks; the day on top is picked as it goes', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    await scroll(tester, -600, times: 40);
    expect(daysBetween(DateTime(2026, 11, 27), state.day), greaterThan(56), reason: 'no end');
    expect(find.textContaining('Week of'), findsWidgets);
    final top = tester.getTopLeft(key('agenda-days')).dy;
    final picked = key('schedule-date-${state.day.month}-${state.day.day}');
    expect(picked, findsOneWidget, reason: 'the day picked is the one on top');
    expect(tester.getTopLeft(picked).dy, lessThan(top + 200));
    expect(
      key('strip-day-${state.day.month}-${state.day.day}').hitTestable(),
      findsOneWidget,
      reason: 'the strip follows',
    );
  });

  testWidgets('and back, before the week it started on', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    await scroll(tester, 600, times: 12);
    expect(state.day.isBefore(DateTime(2026, 11, 23)), isTrue);
    expect(find.text('LAST WEEK'), findsNothing, reason: 'well past it');
  });

  testWidgets('a day picked far away comes to the top, even an empty one', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    final far = DateTime(2027, 6, 1);
    state.selectDay(far);
    await frames(tester, 40);
    final date = key('schedule-date-6-1');
    expect(date, findsOneWidget);
    final top = tester.getTopLeft(key('agenda-days')).dy;
    expect(tester.getTopLeft(date).dy, inInclusiveRange(top, top + 80));
    expect(state.day, far, reason: 'not moved by its own scroll');
    state.selectDay(DateTime(2027, 6, 3));
    await frames(tester, 40);
    expect(key('schedule-date-6-3'), findsOneWidget, reason: 'a near one slides to the top');
    expect(state.day, DateTime(2027, 6, 3));
  });
}
