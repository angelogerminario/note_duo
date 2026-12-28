// The notifications handed to the system (internal 1289–1290): planned from the open vault's
// events and to-dos, again when one changes; the system asked once, and only when the vault has
// something of its own to say; off, or a calendar hidden or turned off, takes them back. Mock
// files in memory, no system.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import 'fake_notifications.dart';
import 'support.dart';

final _now = DateTime(2026, 11, 30, 8); // a Monday, before the morning's
const _standup = 'Events/Work/2026-11-30 Standup.md';

const _files = {
  _standup:
      '---\ntitle: Standup\nallDay: false\ndate: 2026-11-30\nstartTime: 10:30\nendTime: 11:00\nreminder: 10\n---\n',
  'Events/Work/2026-12-01 Offsite.md':
      '---\ntitle: Offsite\nallDay: true\ndate: 2026-12-01\nurgency: urgent\n---\n',
  'To-do.md':
      '---\nkanban-plugin: board\n---\n\n## Inbox\n\n- [ ] Call Sam ⏰ 2026-11-30 14:30\n- [ ] Pay rent ⏫ 📅 2026-12-01\n- [ ] Milk 📅 2026-11-30\n',
};

Future<(ProviderContainer, FakeNotifications, VaultSession)> _open({
  Map<String, String> files = _files,
  Map<String, Object?> preferences = const {},
  FakeNotifications? system,
}) async {
  final fake = system ?? FakeNotifications();
  final (c, session) = await plannerVault(
    files,
    preferences: MemoryPreferencesStore({'planner.holidays': <Object?>[], ...preferences}),
    overrides: [
      notificationsProvider.overrideWithValue(fake),
      clockProvider.overrideWithValue(() => _now),
      alertGatherProvider.overrideWithValue(const Duration(milliseconds: 20)),
    ],
  );
  final sub = c.listen(alertsProvider, (_, _) {});
  addTearDown(sub.close);
  return (c, fake, session);
}

Future<void> _when(bool Function() ok, String what) async {
  for (var i = 0; i < 300 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue, reason: what);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('what is coming is handed over, each with its level and time; the system asked once', () async {
    final (c, system, _) = await _open();
    await _when(() => system.waiting.isNotEmpty, 'handed over');
    final standup = system.named('Standup');
    expect((standup.at, standup.level), (DateTime(2026, 11, 30, 10, 20), NoticeLevel.urgent));
    final call = system.named('Call Sam');
    expect((call.at, call.level), (DateTime(2026, 11, 30, 14, 30), NoticeLevel.normal));
    expect(system.named('Pay rent').at, DateTime(2026, 12, 1, 9));
    expect(system.named('Offsite').level, NoticeLevel.urgent);
    expect(system.waiting.first.level, NoticeLevel.quiet); // today's summary, at 9:00
    expect({for (final n in system.waiting) n.id}, hasLength(system.waiting.length));
    expect(system.asked, 1);
    expect(c.read(alertsProvider).allowed, isTrue);
    final tap = AlertTap.parse(standup.payload)!;
    expect((tap.vault, tap.kind, tap.id, tap.day), ('a', AlertKind.event, _standup, DateTime(2026, 11, 30)));
  });

  test('a to-do ticked off and an event moved are planned again; a plan unchanged is not', () async {
    final (c, system, session) = await _open();
    await _when(() => system.waiting.isNotEmpty, 'handed over');
    final path = VaultPath('To-do.md'), text = await session.vault.readText(path);
    await session.vault.writeText(path, text.replaceFirst('- [ ] Call', '- [x] Call'));
    await _when(() => !system.waiting.any((n) => n.title == 'Call Sam'), 'ticked off: gone');
    final note = await session.vault.readText(VaultPath(_standup));
    await session.vault.writeText(VaultPath(_standup), note.replaceFirst('10:30', '10:45'));
    await _when(() => system.named('Standup').at == DateTime(2026, 11, 30, 10, 35), 'moved');
    final handed = system.handed;
    await c.read(devicePreferencesProvider.notifier).set(showDonePreference, true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect((system.handed, system.asked), (handed, 1));
  });

  test('a calendar’s level on this device, hidden, all off', () async {
    final (c, system, _) = await _open();
    final settings = c.listen(plannerSettingsProvider, (_, _) {});
    addTearDown(settings.close);
    await _when(() => system.waiting.isNotEmpty, 'handed over');
    await settings.read().setCalendarAlerts('Events/Work', Urgency.quiet);
    await _when(() => system.named('Standup').level == NoticeLevel.quiet, 'the calendar’s level');
    expect(system.named('Offsite').level, NoticeLevel.urgent, reason: 'its own urgency');
    await settings.read().setCalendarAlerts('Events/Work', null);
    expect(c.read(devicePreferencesProvider).requireValue.json, isNot(contains('planner.calendarAlerts')));
    await settings.read().setHiddenCalendars({'Events/Work'});
    await _when(() => !system.waiting.any((n) => n.title == 'Standup'), 'hidden');
    expect(system.named('Call Sam').level, NoticeLevel.normal);
    await c.read(devicePreferencesProvider.notifier).set(notifyPreference, false);
    await _when(() => system.waiting.isEmpty, 'off');
  });

  test('a vault with nothing of its own doesn’t ask; a no is kept, and a yes later hands over', () async {
    final (_, quiet, _) = await _open(files: const {'Note.md': 'Hi'});
    await _when(() => quiet.handed > 0, 'planned');
    expect((quiet.asked, quiet.waiting.length), (0, 0));
    final (c, no, _) = await _open(system: FakeNotifications(says: false));
    await _when(() => c.read(alertsProvider).allowed == false && no.asked == 1, 'asked');
    await c.read(devicePreferencesProvider.notifier).set(notifyMorningPreference, 600);
    await _when(() => no.waiting.any((n) => n.at == DateTime(2026, 11, 30, 10)), 'the new morning');
    expect(no.asked, 1);
  });

  test('put off, it asks at something new, not for what was there; Allow asks at once', () async {
    final (c, system, session) = await _open(preferences: {'planner.notifyLater': true});
    await _when(() => system.waiting.isNotEmpty, 'handed over');
    expect(system.asked, 0);
    final path = VaultPath('To-do.md'), text = await session.vault.readText(path);
    await session.vault.writeText(path, '$text- [ ] Book the train 📅 2026-12-03\n');
    await _when(() => system.asked > 0, 'asked for the new one');
    expect(c.read(alertsProvider).allowed, isTrue);
    await c.read(alertsProvider.notifier).allow();
    expect((system.asked, system.settingsOpened), (1, 1), reason: 'the system asks once');

    final (other, again, _) = await _open(preferences: {'planner.notifyLater': true});
    await other.read(alertsProvider.notifier).allow();
    expect((again.asked, again.settingsOpened), (1, 0));
  });

  test('a vault behind Face ID names nothing, not even in what a tap brings back', () async {
    final (_, system, _) = await _open(
      preferences: const {
        'vault.lock': {
          'a': {'isEnabled': true, 'requireAfter': 0},
        },
      },
    );
    await _when(() => system.waiting.isNotEmpty, 'handed over');
    final all = jsonEncode([for (final n in system.waiting) '${n.title}|${n.body}|${n.payload}']);
    for (final word in ['Standup', 'Offsite', 'Sam', 'rent', 'Inbox']) {
      expect(all, isNot(contains(word)));
    }
  });

  test('a tap on a payload of something else is no tap', () {
    expect(AlertTap.parse('nonsense'), isNull);
    expect(AlertTap.parse('{"vault":"a"}'), isNull);
  });
}
