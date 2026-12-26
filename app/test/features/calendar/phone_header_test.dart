// Calendar on a phone (internal 1079, 1087): no bar of its own; the month large over the strip,
// Today and + (New Event, New To-do) in the header; the bar of screens under the page. Mock files.
import 'package:flutter_test/flutter_test.dart';
import 'package:planner/planner.dart';

import '../../layout_rules.dart';
import 'support.dart';

Finder _inHeader(Finder f) => find.descendant(of: key('screen-title'), matching: f);

void main() {
  testWidgets('the header: the month, Today, +; the bar of screens under the page', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    expect(key('phone-bar'), findsNothing);
    for (final k in ['add', 'toggle-sidebar', 'nav-calendar']) {
      expect(key(k).hitTestable(), findsOneWidget, reason: k);
      expectHittable(tester, key(k));
    }
    expect(_inHeader(key('title')), findsOneWidget);
    expectClear(tester, key('add'), key('screen-bar'));

    final state = calState(tester);
    await press(tester, key('strip-day-11-29'));
    expect(state.day, DateTime(2026, 11, 29));
    await press(tester, key('today'));
    expect(sameDay(state.day, busyDay), isTrue, reason: 'Today picks today');

    await press(tester, key('add'));
    expect(key('add-new-menu'), findsOneWidget);
    expect(key('new-event'), findsOneWidget);
    expect(key('new-task'), findsOneWidget);
    await press(tester, key('new-event'));
    expect(key('event-title'), findsOneWidget, reason: 'the event’s editor');
  });

  testWidgets('with room: Today and + in the header, no bar', (tester) async {
    await pumpCalendar(tester, at: busyDay, size: wide);
    expect(key('phone-bar'), findsNothing);
    expect(key('screen-bar'), findsOneWidget, reason: 'the sidebar’s');
    expect(_inHeader(key('today')), findsOneWidget, reason: 'beside the title; off while today shows');
    expectHittable(tester, key('add'));
  });
}
