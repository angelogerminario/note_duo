// The calendar sidebar's sections (internal 1006): Calendars, To-do lists and Holidays fold
// from their titles; + adds a calendar, a list, a country; a hold on a row changes it.
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_manage.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../../shell/support.dart' show sessionOf;
import 'support.dart';

Future<void> _name(WidgetTester tester, String name) async {
  await tester.enterText(field('name-field'), name);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await settle(tester);
}

/// A hold on [row] in the sidebar, then [item] of its menu.
Future<void> _hold(WidgetTester tester, String row, String item) async {
  await sideTo(tester, key(row));
  await tester.longPress(inSide(key(row)));
  await settle(tester);
  await press(tester, key(item));
}

Future<bool> _exists(WidgetTester tester, String path) => sessionOf(tester).vault.exists(VaultPath(path));

void main() {
  loadHolidays();

  testWidgets(
    'Calendars: + makes one; a hold renames it (hidden, it stays hidden) and deletes it after saying how many '
    'events go',
    (tester) async {
      await pumpCalendar(tester, size: wide);
      final state = calState(tester);
      await sideTo(tester, key('side-calendars-action'));
      await press(tester, inSide(key('side-calendars-action')));
      await _name(tester, 'Book club');
      expect(await _exists(tester, 'Events/Book club'), isTrue);
      await settle(tester);
      expect(inSide(key('calendar-Events/Book club')), findsOneWidget);

      final work = state.eventCount('Events/Work');
      expect(work, greaterThan(1));
      state.toggleCalendar('Events/Work');
      // Its events leave Today, above the list: the rows move up before anyone holds one.
      await settle(tester);
      await _hold(tester, 'calendar-Events/Work', 'rename-calendar');
      await _name(tester, 'Office');
      expect((await _exists(tester, 'Events/Office'), await _exists(tester, 'Events/Work')), (true, false));
      await settle(tester);
      expect(state.hidden, contains('Events/Office'));
      expect(state.hidden, isNot(contains('Events/Work')));
      expect(state.eventCount('Events/Office'), work, reason: 'its events read again, in it');

      await _hold(tester, 'calendar-Events/Office', 'delete-calendar');
      expect(find.textContaining('its $work events move'), findsOneWidget);
      await press(tester, key('delete-calendar-confirm'));
      expect(await _exists(tester, 'Events/Office'), isFalse);
      expect(state.eventCount('Events/Office'), 0);
      expect(state.hidden, isNot(contains('Events/Office')));
    },
  );

  testWidgets('To-do lists: + adds one to To-do.md; a hold renames and deletes one', (tester) async {
    await pumpCalendar(tester, size: wide);
    await sideTo(tester, key('side-lists-action'));
    await press(tester, inSide(key('side-lists-action')));
    await _name(tester, 'Errands');
    expect(await noteText(tester, 'To-do.md'), contains('## Errands'));

    await _hold(tester, 'calendar-todo:Home', 'rename-list');
    await _name(tester, 'House');
    expect(await noteText(tester, 'To-do.md'), contains('## House\n'));
    await settle(tester);
    await _hold(tester, 'calendar-todo:House', 'delete-list');
    expect(find.textContaining('from To-do.md'), findsOneWidget);
    await press(tester, key('delete-list-confirm'));
    expect(await noteText(tester, 'To-do.md'), isNot(contains('House')));
  });

  testWidgets(
    'Holidays: + picks a country (then its region), in a colour of its own; a hold changes the region, the '
    'colour, or removes it',
    (tester) async {
      final store = await pumpCalendar(tester, size: wide, region: 'IT');
      final state = calState(tester);
      // Today and To-dos folded: room under the rows for their menus.
      await press(tester, inSide(key('side-today-header')));
      await press(tester, inSide(key('side-next-header')));
      await sideTo(tester, key('side-holidays-action'));
      await press(tester, inSide(key('side-holidays-action')));
      expect(key('country-IT'), findsOneWidget, reason: "the device's country first");
      await tester.enterText(field('command-field'), 'spain');
      await settle(tester);
      expect(key('country-IT'), findsNothing);
      await press(tester, key('country-ES'));
      expect(key('region-none'), findsOneWidget, reason: 'its regions next, the national holidays first');
      await tester.enterText(field('command-field'), 'catal');
      await settle(tester);
      await press(tester, key('region-CT'));
      await settle(tester);
      expect(store.saved?['planner.holidays'], [
        {'country': 'IT', 'color': 'red'},
        {'country': 'ES', 'region': 'CT', 'color': 'orange'},
      ]);
      await sideTo(tester, key('calendar-holidays:ES/CT'));
      expect(inSide(find.text('Spain · Cataluña')), findsOneWidget);
      expect(state.calendarOf('holidays:ES/CT').color, 'orange');

      await _hold(tester, 'calendar-holidays:ES/CT', 'holiday-region');
      await press(tester, key('region-none'));
      await settle(tester);
      expect((store.saved?['planner.holidays'] as List?)?.last, {'country': 'ES', 'color': 'orange'});

      await _hold(tester, 'calendar-holidays:IT', 'calendar-color');
      // A low row's submenu scrolls inside its room.
      await tester.scrollUntilVisible(
        key('set-green'),
        40,
        scrollable: find.ancestor(of: key('set-green'), matching: find.byType(Scrollable)).first,
      );
      await press(tester, key('set-green'));
      await settle(tester);
      expect((store.saved?['planner.holidays'] as List?)?.first, {'country': 'IT', 'color': 'green'});

      await _hold(tester, 'calendar-holidays:ES', 'remove-holidays');
      await settle(tester);
      expect(store.saved?['planner.holidays'], [
        {'country': 'IT', 'color': 'green'},
      ]);
      expect(inSide(key('calendar-holidays:ES')), findsNothing);
    },
  );

  testWidgets('a section folds from its title, kept on the device', (tester) async {
    final store = await pumpCalendar(tester, size: wide, region: 'IT');
    await sideTo(tester, key('calendar-holidays:IT'));
    await tap(tester, inSide(key('side-holidays-header'))); // scrolled to it
    expect(inSide(key('calendar-holidays:IT')).hitTestable(), findsNothing, reason: 'folded away');
    expect(store.saved?['sidebar.folded'], contains('calendar-holidays'));
    await press(tester, inSide(key('side-holidays-header')));
    expect(inSide(key('calendar-holidays:IT')).hitTestable(), findsOneWidget);
  });
}
