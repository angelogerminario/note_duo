// The Calendar's changes, written to the vault: a new event a note of its calendar, Delete its note to
// the trash ("this time only" a skipped day of its series), to-dos ticked, added and changed in
// To-do.md, a calendar's colour its folder's look. Mock files.
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:note_duo/features/calendar/cal_manage.dart';
import 'package:note_duo/features/calendar/cal_model.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/app_screen.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';

import '../../shell/support.dart' show FakeVaultHost, hostWith;
import 'support.dart';

/// The mock vault's note of the event named [title].
String pathOf(String title) =>
    mockPlannerFiles(today).keys.firstWhere((p) => p.startsWith('Events/') && p.endsWith(' $title.md'));

Future<String> todoText(WidgetTester tester) async => (await noteText(tester, 'To-do.md'))!;

void main() {
  testWidgets('a new event from +: a note in the first calendar, shown at once', (tester) async {
    await pumpCalendar(tester);
    await press(tester, inPage(key('add')));
    await press(tester, key('new-event'));
    await type(tester, 'event-title', 'Pizza night');
    await tap(tester, key('event-save'));
    expect(inPage(key('event-Pizza night')), findsWidgets, reason: 'shown before the notes are read again');
    final path = calState(tester).events.firstWhere((e) => e.title == 'Pizza night').id;
    expect(path, 'Events/Family/2026-11-30 Pizza night.md');
    final note = (await noteText(tester, path))!;
    expect(note, contains('title: Pizza night'));
    expect(note, contains('startTime: 10:00'), reason: 'the picked day at 10:00');
  });

  testWidgets("a new to-do from +: the To-do screen's editor, written on Add To-do (internal 1165)", (
    tester,
  ) async {
    await pumpCalendar(tester);
    final before = await todoText(tester);
    await press(tester, inPage(key('add')));
    await press(tester, key('new-task'));
    await tap(tester, key('todo-add'));
    expect(key('todo-title'), findsOneWidget, reason: 'Add waits for words');
    await type(tester, 'todo-title', 'Pick up the parcel');
    for (final k in ['due', 'due-Tomorrow', 'flag', 'flag-flagged', 'todo-link']) {
      await tap(tester, key(k));
      await closed(tester);
    }
    await type(tester, 'todo-link', 'https://parcel.example');
    expect(await todoText(tester), before, reason: 'nothing written before Add To-do');
    await tap(tester, key('todo-add'));
    await closed(tester);
    final text = await todoText(tester);
    final line = text.split('\n').firstWhere((l) => l.contains('Pick up the parcel'));
    expect(line, startsWith('- [ ] Pick up the parcel'));
    expect(line, contains('📅 2026-12-01'));
    expect(line, contains('⏫'), reason: 'flagged');
    expect(text, contains('$line\n    https://parcel.example\n'));
  });

  testWidgets("Delete: an event's note goes; one time of a series only skips its day", (tester) async {
    await pumpCalendar(tester);
    await tap(tester, inPage(key('event-Lunch with Sam')).first);
    expect(key('event-detail'), findsOneWidget);
    await tap(tester, key('detail-delete'));
    expect(await noteText(tester, pathOf('Lunch with Sam')), isNull);
    expect(inPage(key('event-Lunch with Sam')), findsNothing);
    // Its notice puts it back.
    await press(tester, key('notice-undo'));
    expect(await noteText(tester, pathOf('Lunch with Sam')), isNotNull);
    expect(inPage(key('event-Lunch with Sam')), findsWidgets);

    await tap(tester, inPage(key('event-Standup')).first);
    await tap(tester, key('detail-delete'));
    await press(tester, key('delete-one'));
    final series = (await noteText(tester, pathOf('Standup')))!;
    expect(series, contains('skipDates'));
    expect(series, contains('2026-11-30'));
    expect(calState(tester).on(today).where((o) => o.event.title == 'Standup'), isEmpty);
    expect(calState(tester).on(DateTime(2026, 12, 1)).where((o) => o.event.title == 'Standup'), isNotEmpty);
  });

  testWidgets('Open Note: the event as a note, in Notes', (tester) async {
    await pumpCalendar(tester);
    await tap(tester, inPage(key('event-Lunch with Sam')).first);
    await tap(tester, key('detail-note'));
    final c = container(tester);
    expect(c.read(appScreenProvider), AppScreen.notes);
  });

  testWidgets('to-dos: ticked, changed in their editor', (tester) async {
    await pumpCalendar(tester);
    await tap(tester, inPage(key('check-Book the car’s service')));
    expect(await todoText(tester), contains('- [x] Book the car’s service'));

    // The To-do screen's editor (internal 1164).
    await tap(tester, inPage(key('todo-Water the plants')).first);
    await type(tester, 'todo-title', 'Water the ferns');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    final text = await todoText(tester);
    expect(text, contains('- [ ] Water the ferns 📅 2026-12-01'));
    expect(text, isNot(contains('Water the plants')));
  });

  testWidgets("a calendar's colour: its folder's look", (tester) async {
    await pumpCalendar(tester, size: wide);
    await press(tester, inSide(key('side-today-header')));
    await press(tester, inSide(key('side-next-header')));
    await tester.longPress(inSide(key('calendar-Events/Work')));
    await settle(tester);
    await press(tester, key('calendar-color'));
    await press(tester, key('set-red'));
    expect(await noteText(tester, 'Events/Work/.noteduo-folder.json'), contains('"red"'));
    expect(calState(tester).calendarOf('Events/Work').color, 'red');
  });

  testWidgets('a vault that cannot be written: the calendar only shows', (tester) async {
    await pumpCalendar(
      tester,
      overrides: [eventWritesProvider.overrideWithValue(null), todoEditsProvider.overrideWithValue(null)],
    );
    expect(inPage(key('add')), findsNothing);
    final tick = tester.widget<FCheckbox>(inPage(key('check-Book the car’s service')));
    expect(tick.enabled, isFalse, reason: "a to-do can't be ticked either");
    await tap(tester, inPage(key('event-Lunch with Sam')).first);
    expect(key('detail-delete'), findsNothing);
    expect(key('detail-edit'), findsNothing);
    expect(key('detail-note'), findsOneWidget);
  });

  group('a vault that stops taking writes', () {
    late FakeVaultHost host;
    setUp(() async => host = await hostWith(mockPlannerFiles(today)));

    CalEvent event(WidgetTester tester, String title) =>
        calState(tester).events.firstWhere((e) => e.title == title);

    testWidgets('an event moved goes back to where its note has it, said once; the next one is written', (
      tester,
    ) async {
      await pumpCalendar(tester, host: host);
      final lunch = event(tester, 'Lunch with Sam'), path = pathOf('Lunch with Sam');
      final before = await noteText(tester, path);
      final said = <String>[];
      container(tester).listen(saveProblemsProvider, (_, next) => said.add(next!.words));
      host.refuses = (path) => path.startsWith('Events/');
      final later = lunch.copyWith(title: 'Late lunch');
      calState(tester)
        ..saveEvent(later)
        ..saveEvent(later.copyWith(title: 'Later lunch'));
      expect(calState(tester).events.any((e) => e.title == 'Later lunch'), isTrue, reason: 'at once');
      await settle(tester);
      expect(event(tester, 'Lunch with Sam').start, lunch.start);
      expect(said, ['Couldn’t save this event: the disk is full']);
      expect(key('save-problem'), findsOneWidget);
      expect(await noteText(tester, path), before);

      host.refuses = (_) => false;
      calState(tester).saveEvent(later);
      await settle(tester);
      expect(await noteText(tester, event(tester, 'Late lunch').id), contains('title: Late lunch'));
    });

    testWidgets('one day of a series changed: no lone event left behind', (tester) async {
      await pumpCalendar(tester, host: host);
      final standup = event(tester, 'Standup');
      final count = calState(tester).events.length;
      // Only the series' own note refuses: its day can't be skipped.
      host.refuses = (path) => path == standup.id;
      calState(tester).saveEvent(standup.copyWith(title: 'Moved standup'), only: today);
      await settle(tester);
      expect(calState(tester).events.length, count);
      expect(calState(tester).events.any((e) => e.title == 'Moved standup'), isFalse);
      final files = host.files['a']!;
      final names = [for (final e in await files.list('Events/Work')) e.name];
      expect(names.where((n) => n.contains('Moved standup')), isEmpty);
      expect(key('save-problem'), findsOneWidget);
    });

    testWidgets('an event whose note is gone: no failure, it only leaves', (tester) async {
      await pumpCalendar(tester, host: host);
      final lunch = event(tester, 'Lunch with Sam');
      await host.files['a']!.delete(lunch.id);
      calState(tester).saveEvent(lunch.copyWith(title: 'Late lunch'));
      await settle(tester);
      expect(key('save-problem'), findsNothing);
      expect(calState(tester).events.any((e) => e.title == 'Late lunch'), isFalse);
    });

    testWidgets("a calendar's colour goes back too", (tester) async {
      await pumpCalendar(tester, host: host);
      final color = calState(tester).calendarOf('Events/Work').color;
      host.refuses = (path) => path.startsWith('Events/');
      calState(tester).setCalendarColor('Events/Work', CalColor.values.firstWhere((c) => c.name != color));
      await settle(tester);
      expect(calState(tester).calendarOf('Events/Work').color, color);
      expect(find.textContaining('Couldn’t save this calendar'), findsOneWidget);
    });
  });
}
