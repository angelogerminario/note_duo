// The Calendar's views: Planner's strip unfolding into the month, Schedule, the details, the
// sidebar's views and calendars, the views kept on the device, the holidays, search; with room Week
// and Month, "New" beside a day, a to-do dragged onto a day, this time only. Mock files.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/event_detail.dart';
import 'package:note_duo/features/calendar/time_grid.dart';
import 'package:planner/planner.dart';

import 'support.dart';

/// A tap on a day of the month away from its pills (its bottom right corner).
Future<void> tapDay(WidgetTester tester, String day) async {
  await tester.tapAt(tester.getRect(key('pill-day-$day')).topRight + const Offset(-10, 16));
  await settle(tester);
}

/// The phone's sidebar, opened by ☰ beside the bar of screens (internal 1079).
Future<void> openSide(WidgetTester tester) => tap(tester, key('toggle-sidebar'));

void main() {
  loadHolidays();
  setUpAll(loadFonts);

  group('a phone', () {
    testWidgets('every view builds; Schedule marks now between the standup and lunch', (tester) async {
      await pumpCalendar(tester);
      final state = calState(tester);
      final now = tester.getRect(key('schedule-now'));
      expect(now.top, greaterThanOrEqualTo(tester.getRect(key('event-Standup').first).bottom - 0.5));
      expect(now.bottom, lessThanOrEqualTo(tester.getRect(key('event-Lunch with Sam').first).top + 0.5));
      for (final v in CalView.phone) {
        state.showView(v, wide: false);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$v');
      }
    });

    testWidgets('the title unfolds the strip into the month; a day of it shows under it', (tester) async {
      await pumpCalendar(tester);
      final state = calState(tester);
      expect(key('fold-strip').hitTestable(), findsOneWidget);
      await tap(tester, inPage(key('title')));
      expect((state.fold, state.view), (Fold.full, CalView.month));
      // Told through the state, the fold springs from the next frame on.
      await settle(tester);
      expect(key('fold-month').hitTestable(), findsOneWidget);
      await press(tester, key('pill-day-12-3'));
      expect((state.day, state.view), (DateTime(2026, 12, 3), CalView.schedule));
      await settle(tester);
      expect(key('fold-strip').hitTestable(), findsOneWidget);
      final date = tester.getRect(key('schedule-date-12-3'));
      expect(date.top, lessThan(tester.getRect(key('view-schedule')).top + 60), reason: 'its day on top');
    });

    testWidgets("an event's details in a sheet: its call, its reminder, its calendar", (tester) async {
      await pumpCalendar(tester);
      await tap(tester, inPage(key('event-Standup')).first);
      expect(key('event-detail'), findsOneWidget);
      expect(find.text('Join Google Meet'), findsOneWidget);
      expect(find.text('5 minutes before'), findsOneWidget);
      expect(find.descendant(of: key('event-detail'), matching: find.text('Work')), findsOneWidget);
    });

    testWidgets("a repeating event's colour: every one of them, in its note", (tester) async {
      await pumpCalendar(tester);
      final state = calState(tester);
      state.selectDay(DateTime(2026, 12, 1));
      await settle(tester);
      await tap(tester, inPage(key('event-Italian class')).first);
      await tap(tester, key('detail-edit'));
      await tap(tester, key('picker-Color'));
      await tap(tester, key('color-green'));
      await tap(tester, key('event-save'));
      expect(key('save-menu'), findsNothing, reason: 'a colour is the whole series: nothing to ask');
      for (var i = 0; i < 4; i++) {
        final o = state
            .on(addDays(DateTime(2026, 12, 1), 7 * i))
            .firstWhere((o) => o.event.title == 'Italian class');
        expect(state.colorOfEvent(o.event), 'green');
      }
      final path = state.events.firstWhere((e) => e.title == 'Italian class').id;
      expect(await noteText(tester, path), contains('color: green'));
    });

    testWidgets('the sidebar: a view picked shows (the sidebar makes way), a section hidden', (tester) async {
      final store = await pumpCalendar(tester);
      final state = calState(tester);
      await openSide(tester);
      await tap(tester, inSide(key('drawer-month')));
      expect(state.view, CalView.month);
      await settle(tester);
      expect(inPage(key('fold-month')).hitTestable(), findsOneWidget, reason: 'the page in view again');
      expect(
        store.saved?['planner.calendarView'],
        'month|week',
        reason: "kept on the device: the phone's, Week's",
      );
      await openSide(tester);
      // A hold on the section's title: Hide All.
      await tester.ensureVisible(inSide(key('side-calendars-header')));
      await tester.longPress(inSide(key('side-calendars-header')));
      await settle(tester);
      await tap(tester, key('side-calendars-all'));
      expect(state.hidden, containsAll(['Events/Work', 'Events/Personal']));
      expect(state.on(today).where((o) => o.event.title == 'Standup'), isEmpty);
      expect(store.saved?['planner.hiddenCalendars'], isNotNull, reason: 'kept on the device, by vault');
    });

    testWidgets('the views kept on the device: it opens on them', (tester) async {
      await pumpCalendar(tester, preferences: {'calendarView': 'threeDays|month'});
      expect(calState(tester).view, CalView.threeDays);
      expect(key('view-3days'), findsOneWidget);
    });

    testWidgets('left on To-dos, which is gone (internal 1760): it opens on Schedule', (tester) async {
      await pumpCalendar(tester, preferences: {'calendarView': 'tasks|month'});
      expect(calState(tester).view, CalView.schedule);
      await openSide(tester);
      expect(key('drawer-month'), findsOneWidget);
      expect(key('drawer-tasks'), findsNothing);
    });

    testWidgets("the device's region's holidays: a section of their own, hidden like a calendar", (
      tester,
    ) async {
      final store = await pumpCalendar(tester, region: 'IT');
      final state = calState(tester);
      final holiday = state.on(DateTime(2026, 12, 8)).first.event;
      expect(
        (holiday.title, holiday.calendar, holiday.allDay),
        ('Immaculate Conception', 'holidays:IT', true),
      );
      await openSide(tester);
      await sideTo(tester, key('calendar-holidays:IT'));
      expect(inSide(find.text('Italy')), findsOneWidget, reason: "the country's row");
      await tap(tester, inSide(key('calendar-holidays:IT')));
      expect(state.on(DateTime(2026, 12, 8)).where((o) => o.event.calendar == 'holidays:IT'), isEmpty);
      expect('${store.saved?['planner.hiddenCalendars']}', contains('holidays:IT'));
    });

    testWidgets('search: events and to-dos; an event found picks its day', (tester) async {
      await pumpCalendar(tester);
      final state = calState(tester);
      await openSide(tester);
      await tester.enterText(
        find.descendant(of: inSide(key('search')), matching: find.byType(EditableText)),
        'lis',
      );
      await settle(tester);
      expect(inSide(key('found-Lisbon')), findsOneWidget);
      expect(inSide(key('found-Flight to Lisbon')), findsOneWidget);
      await tap(tester, inSide(key('found-Lisbon')));
      expect((state.day, state.view), (DateTime(2026, 12, 10), CalView.schedule));
    });
  });

  group('with room', () {
    testWidgets('Week first, then Month by its tab; ⌘1 and ⌘2 too; the arrows turn it', (tester) async {
      final store = await pumpCalendar(tester, size: wide);
      final state = calState(tester);
      expect(state.wideView, CalView.week, reason: 'with room, Week first');
      for (final v in CalView.wide.reversed) {
        await tap(tester, inPage(key('tab-${v.name}')));
        expect(tester.takeException(), isNull, reason: '$v');
        expect(state.wideView, v);
      }
      await tap(tester, inPage(key('tab-month')));
      expect(store.saved?['planner.calendarView'], 'schedule|month');
      await tap(tester, inPage(key('forward')));
      expect(state.month, DateTime(2026, 12), reason: 'Month turns the month shown');
      expect(state.day, today, reason: 'nothing picked');
      await tap(tester, inPage(key('today')));
      expect(state.month, DateTime(2026, 11));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(tester);
      expect(state.wideView, CalView.week, reason: '⌘1: Week');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(tester);
      expect(state.wideView, CalView.month, reason: '⌘2: Month');
    });

    testWidgets("a pill's details open beside it; Join names the call", (tester) async {
      await pumpCalendar(tester, size: wide, preferences: {'calendarView': 'schedule|month'});
      await press(
        tester,
        find
            .byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  RegExp(r'^pill-\d+-\d+-Standup$').hasMatch((w.key! as ValueKey<String>).value),
            )
            .hitTestable()
            .first,
      );
      expect(key('event-detail'), findsOneWidget);
      expect(find.text('Join Google Meet'), findsOneWidget);
      await tap(tester, key('detail-close'));
      await closed(tester);
      expect(key('event-detail'), findsNothing);
    });

    testWidgets('details closed are gone, though the calendar is redrawn as they fade', (tester) async {
      await pumpCalendar(tester, size: wide);
      final state = calState(tester);
      Finder tile(String title) =>
          inPage(find.byWidgetPredicate((w) => w is DetailAnchor && w.o.event.title == title)).hitTestable();
      Future<void> closeAnd(void Function() then) async {
        await press(tester, tile('Standup').first);
        await closed(tester); // Its fade in, to the end.
        expect(key('event-detail'), findsOneWidget);
        await tester.tap(key('detail-close'));
        expect(state.detail.value, isNull);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));
        expect(key('event-detail'), findsOneWidget, reason: 'fading');
        then();
        await settle(tester);
        await closed(tester);
      }

      // A save lands meanwhile.
      final standup = tester.widget<DetailAnchor>(tile('Standup').first).o.event;
      await closeAnd(() => state.saveEvent(standup.copyWith(notes: 'Bring the plan')));
      expect(key('event-detail'), findsNothing);
      // Another event's details open and close.
      final other = tester
          .widgetList<DetailAnchor>(inPage(find.byType(DetailAnchor)))
          .firstWhere((a) => a.o.event.title != 'Standup');
      await closeAnd(() => state.detail.value = 'main||${other.o.key}');
      state.detail.value = null;
      await settle(tester);
      await closed(tester);
      expect(key('event-detail'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('"New" beside a day adds an event, or a to-do to To-do.md', (tester) async {
      await pumpCalendar(tester, size: wide, preferences: {'calendarView': 'schedule|month'});
      final state = calState(tester);
      await tapDay(tester, '11-19');
      expect(key('quick-new'), findsOneWidget);
      await tester.enterText(
        find.descendant(of: key('quick-title'), matching: find.byType(EditableText)),
        'Call Ada',
      );
      await tap(tester, key('quick-save'));
      await closed(tester);
      expect(
        state.events.where((e) => e.title == 'Call Ada' && sameDay(e.start, DateTime(2026, 11, 19))),
        hasLength(1),
      );
      await tapDay(tester, '11-18');
      await tap(tester, find.descendant(of: key('quick-kind'), matching: find.text('To-do')));
      await tester.enterText(
        find.descendant(of: key('quick-title'), matching: find.byType(EditableText)),
        'Buy stamps',
      );
      await tap(tester, key('quick-save'));
      await closed(tester);
      expect(await noteText(tester, 'To-do.md'), contains('- [ ] Buy stamps 📅 2026-11-18'));
    });

    testWidgets("New's More Options: the To-do screen's editor with what was typed (internal 1165)", (
      tester,
    ) async {
      await pumpCalendar(tester, size: wide, preferences: {'calendarView': 'schedule|month'});
      await tapDay(tester, '11-18');
      await tap(tester, find.descendant(of: key('quick-kind'), matching: find.text('To-do')));
      await tester.enterText(
        find.descendant(of: key('quick-title'), matching: find.byType(EditableText)),
        'Buy stamps',
      );
      await tap(tester, key('quick-more'));
      await closed(tester);
      expect(find.descendant(of: key('todo-title'), matching: find.text('Buy stamps')), findsOneWidget);
      expect(find.descendant(of: key('due'), matching: find.text('18 Nov')), findsOneWidget);
      await tap(tester, key('todo-add'));
      await closed(tester);
      expect(await noteText(tester, 'To-do.md'), contains('- [ ] Buy stamps 📅 2026-11-18'));
    });

    testWidgets("the sidebar's to-dos are the To-do screen's: its headings, its field, its menu", (
      tester,
    ) async {
      await pumpCalendar(tester, size: wide);
      expect(inSide(key('group-Tomorrow')), findsOneWidget, reason: "Upcoming's heading (internal 1164)");
      expect(inSide(key('group-Today')), findsNothing, reason: 'today is in its Today');
      expect(inSide(key('quick-add-upcoming')), findsOneWidget);
      final row = inSide(key('todo-Water the plants'));
      await tester.ensureVisible(row);
      await settle(tester);
      final hold = await tester.startGesture(tester.getCenter(row));
      await tester.pump(const Duration(milliseconds: 600));
      await hold.up();
      await settle(tester);
      await press(tester, key('todo-flag'));
      final line = (await noteText(tester, 'To-do.md'))!.split('\n').firstWhere((l) => l.contains('Water'));
      expect(line, contains('⏫'), reason: 'held still: its menu, Flag');
    });

    testWidgets('a to-do dragged from the sidebar onto a day takes that day', (tester) async {
      await pumpCalendar(tester, size: wide, preferences: {'calendarView': 'schedule|month'});
      await press(tester, inSide(key('side-today-header')));
      final row = inSide(key('todo-Water the plants'));
      await tester.ensureVisible(row);
      await settle(tester);
      final from = tester.getCenter(row), to = tester.getCenter(key('pill-day-12-3'));
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 600)); // a hold, as a file in the sidebar
      await gesture.moveTo(Offset.lerp(from, to, 0.5)!);
      await tester.pump();
      await gesture.moveTo(to);
      await tester.pump();
      await gesture.up();
      await settle(tester);
      expect(await noteText(tester, 'To-do.md'), contains('- [ ] Water the plants 📅 2026-12-03'));
    });

    testWidgets('a repeating event changed for this time only keeps the others', (tester) async {
      await pumpCalendar(tester, size: wide, preferences: {'calendarView': 'schedule|month'});
      final state = calState(tester);
      await press(tester, inSide(key('event-Standup')).first);
      await tap(tester, key('detail-edit'));
      await tester.enterText(
        find.descendant(of: key('event-title'), matching: find.byType(EditableText)),
        'Standup (short)',
      );
      await settle(tester);
      await tap(tester, key('event-save'));
      expect(key('save-menu'), findsOneWidget);
      await tap(tester, key('save-one'));
      expect(state.on(today).map((o) => o.event.title), contains('Standup (short)'));
      expect(state.on(DateTime(2026, 12, 1)).map((o) => o.event.title), contains('Standup'));
      await settle(tester);
      final single = state.events.firstWhere((e) => e.title == 'Standup (short)');
      expect(single.series, isNotNull, reason: 'read again from its note, naming its series');
    });

    testWidgets("the band over Week keeps two rows; +N more lists the day's", (tester) async {
      await pumpCalendar(tester, size: wide);
      final state = calState(tester);
      final more = key('band-more-11-30');
      expect(more, findsOneWidget);
      final words = find.descendant(of: more, matching: find.textContaining(' more'));
      final hidden = int.parse(
        RegExp(r'\+(\d+) more').firstMatch(tester.widget<Text>(words).data!)!.group(1)!,
      );
      expect(hidden, greaterThan(0));
      // Tapped where it is: `tap`'s ensureVisible would scroll kalender's week pages to it.
      await tester.tap(more);
      await settle(tester);
      expect(state.day, today);
      final items = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('band-item-'),
      );
      expect(items, findsNWidgets(hidden + TimeGrid.bandRows));
      final task = state.tasksDue(today).first;
      await tap(tester, key('band-item-${task.title}'));
      await closed(tester);
      expect(key('todo-title'), findsOneWidget, reason: "a to-do opens the To-do screen's editor");
    });
  });
}
