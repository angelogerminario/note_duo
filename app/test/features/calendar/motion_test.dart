// The calendar's other view, and a day picked away from the one shown: they come by themselves, the last one gone.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalender/kalender.dart';

import 'support.dart';

/// The shown pages of each [KalenderView]: the first day of their range.
List<DateTime> shownDays(WidgetTester tester) => [
  for (final v in tester.widgetList<KalenderView>(find.byType(KalenderView)))
    v.kalenderController.visibleDateTimeRange.value.start.toLocal(),
];

final pointer = TargetPlatformVariant.only(TargetPlatform.macOS);

void main() {
  setUpAll(loadFonts);

  testWidgets('the next view is there at once; the month folded, it takes taps', (tester) async {
    await pumpCalendar(tester, at: busyDay, size: wide, preferences: {'calendarView': 'schedule|month'});
    await tester.tap(key('tab-week'));
    await tester.pump();
    expect(key('view-week'), findsOneWidget);
    expect(key('view-schedule'), findsNothing);
    await settle(tester);
    expect(key('view-week').hitTestable(), findsOneWidget);
    expect(key('strip-day-11-24').hitTestable(), findsOneWidget);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }, variant: pointer);

  testWidgets('a day far away and the next week: their page, the last one gone', (tester) async {
    await pumpCalendar(tester, at: busyDay, size: wide, preferences: {'calendarView': 'schedule|month'});
    final state = calState(tester);
    state.selectDay(DateTime(2027, 3, 10));
    await settle(tester);
    await settle(tester); // the month's own glide starts a frame later
    expect(key('pill-day-11-27'), findsNothing);
    expect(key('pill-day-3-10'), findsOneWidget);

    await tap(tester, key('tab-week'));
    expect(shownDays(tester), [DateTime(2027, 3, 8)]);
    state.selectDay(DateTime(2026, 11, 27));
    await settle(tester);
    expect(shownDays(tester), [DateTime(2026, 11, 23)]);

    await tap(tester, key('forward'));
    await settle(tester); // kalender sets its range after the turn
    expect(find.byType(KalenderView), findsOneWidget, reason: 'a week on: the same pages, scrolled');
    expect(shownDays(tester), [DateTime(2026, 11, 30)]);
    expect(state.day, DateTime(2026, 11, 27), reason: "Week's arrows pick nothing");
    expect(tester.takeException(), isNull);

    // A day far away: Week begins anew at its week (kalender's band broke flying past the days
    // between).
    state.selectDay(DateTime(2027, 3, 10));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(shownDays(tester), [DateTime(2027, 3, 8)]);
  }, variant: pointer);
}
