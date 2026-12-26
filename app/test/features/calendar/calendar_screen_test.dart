// The Calendar screen: the vault's events, To-do.md's to-dos and the holidays in Planner on a phone,
// Week and Month with room; its search, views and calendars in the app's sidebar. Mock files.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';

import 'support.dart';

void main() {
  loadHolidays();

  testWidgets('a phone: Schedule under the strip, today first, its events and to-dos', (tester) async {
    await pumpCalendar(tester);
    final state = calState(tester);
    expect((state.view, state.fold), (CalView.schedule, Fold.strip));
    // "Nov 2026": the test font's words are about twice as wide as the app's.
    expect(inPage(find.text('Nov 2026')), findsOneWidget, reason: "the header's month, short when it must");
    expect(inPage(key('schedule-today')), findsOneWidget);
    expect(inPage(key('event-Lunch with Sam')), findsWidgets);
    expect(inPage(key('event-Standup')), findsWidgets, reason: 'a series: its time today');
    expect(inPage(key('todo-Book the car’s service')), findsOneWidget, reason: 'a to-do due today');
  });

  testWidgets('with room: Week under the strip, the sidebar its sections', (tester) async {
    await pumpCalendar(tester, size: wide, calendarsOpen: false);
    final state = calState(tester);
    expect(state.wideView, CalView.week);
    expect(inSide(key('side-today')), findsOneWidget);
    expect(inSide(key('event-Standup')).first.hitTestable(), findsOneWidget, reason: "today's events");
    // Today folded, the sections under it come up (built as they come into view).
    await press(tester, inSide(key('side-today-header')));
    expect(inSide(key('todo-Book the car’s service')).hitTestable(), findsNothing, reason: 'folded away');
    expect(inSide(key('side-next')), findsOneWidget);
    expect(inSide(key('todo-Send the slides to the team')), findsOneWidget, reason: 'due tomorrow');
    await press(tester, inSide(key('side-next-header')));
    expect(inSide(key('side-calendars')), findsNothing, reason: 'folded at first');
    expect(find.textContaining(' shown'), findsOneWidget, reason: 'its title says how many show');
    await press(tester, inSide(key('side-all-header')));
    expect(inSide(key('side-calendars')), findsOneWidget);
    expect(inSide(key('side-lists')), findsOneWidget);
    expect(inSide(key('calendar-Events/Work')), findsOneWidget);
    expect(inSide(key('calendar-todo:Work')), findsOneWidget, reason: "To-do.md's lists, by their headings");
    expect(inPage(key('view-tabs')), findsOneWidget);
  });
}
