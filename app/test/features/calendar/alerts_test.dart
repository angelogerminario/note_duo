// Notifications in the Calendar (internal 1289, 1291): the reminder a new event begins with, an
// event's own urgency and an all-day one's reminder in its note, a calendar's level in its menu,
// a notification tapped. Mock files, the system's notifications in memory.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/event_alerts.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';
import 'package:planner/planner.dart';

import '../../planner_data/fake_notifications.dart';
import 'support.dart';

const _dentist = 'Events/Work/2026-12-02 Dentist.md';
const _files = {
  _dentist:
      '---\ntitle: Dentist\nallDay: false\ndate: 2026-12-02\nstartTime: 15:30\nendTime: 16:00\nreminder: 30\n---\n',
  'Events/Work/2026-11-30 Fair.md': '---\ntitle: Fair\nallDay: true\ndate: 2026-11-30\n---\n',
  'To-do.md': '---\nkanban-plugin: board\n---\n\n## Inbox\n\n- [ ] Call Sam ⏰ 2026-11-30 14:30\n',
};

Future<FakeNotifications> _pump(
  WidgetTester tester, {
  Size size = phone,
  Map<String, Object?> preferences = const {},
}) async {
  final system = FakeNotifications();
  await pumpCalendar(tester, size: size, files: _files, preferences: preferences, notifications: system);
  await _planned(tester);
  return system;
}

/// Past the time changes gather.
Future<void> _planned(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await settle(tester);
}

void main() {
  testWidgets('a new event reminds 10 minutes before, or as Settings says; its own urgency in its note', (
    tester,
  ) async {
    final system = await _pump(tester);
    expect(system.named('Dentist').at, DateTime(2026, 12, 2, 15));
    await press(tester, inPage(key('add')));
    await press(tester, key('new-event'));
    await type(tester, 'event-title', 'Pizza night');
    await tap(tester, key('picker-Urgency'));
    await press(tester, key('urgency-quiet'));
    await closed(tester);
    await tap(tester, key('event-save'));
    final id = calState(tester).events.firstWhere((e) => e.title == 'Pizza night').id;
    expect(await noteText(tester, id), allOf(contains('reminder: 10\n'), contains('urgency: quiet\n')));

    await container(tester).read(devicePreferencesProvider.notifier).set(newEventReminderPreference, null);
    await settle(tester);
    await press(tester, inPage(key('add')));
    await press(tester, key('new-event'));
    await type(tester, 'event-title', 'Nap');
    await tap(tester, key('event-save'));
    final nap = calState(tester).events.firstWhere((e) => e.title == 'Nap').id;
    expect(await noteText(tester, nap), isNot(contains('reminder')));
  });

  testWidgets('an event edited: urgent, then as its calendar; an all-day one reminds days before', (
    tester,
  ) async {
    await _pump(tester);
    final before = await noteText(tester, _dentist);
    calState(tester).selectDay(DateTime(2026, 12, 2));
    await settle(tester);
    Future<void> edit(String title, String picker, String item) async {
      await tap(tester, inPage(key('event-$title')).first);
      await tap(tester, key('detail-edit'));
      await tap(tester, key(picker));
      await press(tester, key(item));
      await closed(tester);
      await tap(tester, key('event-save'));
      await closed(tester);
    }

    await edit('Dentist', 'picker-Urgency', 'urgency-normal');
    expect(await noteText(tester, _dentist), contains('urgency: normal\n'));
    await edit('Dentist', 'picker-Urgency', 'urgency-calendar');
    expect(await noteText(tester, _dentist), before);

    calState(tester).selectDay(today);
    await settle(tester);
    await edit('Fair', 'picker-Reminder', 'reminder-days-1');
    expect(await noteText(tester, 'Events/Work/2026-11-30 Fair.md'), contains('reminder: 1440\n'));
  });

  testWidgets('a calendar’s level from its menu, on this device', (tester) async {
    final system = await _pump(tester, size: wide);
    expect(system.named('Dentist').level, NoticeLevel.urgent);
    await sideTo(tester, key('calendar-Events/Work'));
    await tester.longPress(inSide(key('calendar-Events/Work')));
    await settle(tester);
    await press(tester, key('calendar-alerts'));
    await press(tester, key('alerts-off'));
    await _planned(tester);
    expect(calState(tester).alertLevel('Events/Work'), Urgency.off);
    expect([for (final n in system.waiting) n.title], isNot(contains('Dentist')));
    expect(system.named('Call Sam').level, NoticeLevel.normal);
  });

  testWidgets('a notification tapped: its event opens on its day; a to-do’s in To-do', (tester) async {
    final system = await _pump(tester, preferences: {'screen': 'notes'});
    system.tap(system.named('Dentist').payload);
    await _planned(tester);
    expect(key('calendar-screen'), findsOneWidget);
    expect(calState(tester).day, DateTime(2026, 12, 2));
    expect(key('event-detail'), findsOneWidget);
    expect(find.descendant(of: key('sheet-header'), matching: find.text('Dentist')), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await closed(tester);
    expect(key('event-detail'), findsNothing);

    system.tap(system.named('Call Sam').payload);
    await _planned(tester);
    expect(key('todo-title'), findsOneWidget);
    expect(key('todo-remind'), findsOneWidget);
  });
}
