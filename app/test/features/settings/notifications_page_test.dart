// Settings › Notifications (internal 1289): on or off, the morning and its summary, the reminder
// new events begin with, what comes next; asking the system, or where it can't. Mock files.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';

import '../../planner_data/fake_notifications.dart';
import '../../shell/support.dart';

const _todo = '---\nkanban-plugin: board\n---\n\n## Inbox\n\n- [ ] Call Sam ⏰ 2026-11-30 14:30\n';

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key), warnIfMissed: false); // a switch's row takes its tap
  await tester.pumpAndSettle();
}

Future<MemoryPreferencesStore> _open(
  WidgetTester tester,
  Notifications system, {
  Map<String, Object?> preferences = const {},
}) async {
  final store = MemoryPreferencesStore({'planner.holidays': <Object?>[], ...preferences});
  await pumpNoteDuo(
    tester,
    await hostWith(const {'To-do.md': _todo}),
    alphaOpen(),
    preferences: store,
    notifications: system,
    overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 11, 30, 8))],
  );
  await tester.pump(const Duration(seconds: 3));
  await press(tester, LogicalKeyboardKey.comma, meta: true);
  await _tap(tester, 'settings-notifications');
  return store;
}

void main() {
  testWidgets('the morning, its summary, new events’ reminder: kept, and planned again', (tester) async {
    final system = FakeNotifications();
    final store = await _open(tester, system);
    expect(_key('notify-allow'), findsNothing);
    expect(find.descendant(of: _key('notify-next-0'), matching: find.text('Call Sam')), findsOneWidget);

    await _tap(tester, 'notify-morning');
    await _tap(tester, 'notify-morning-480');
    await _tap(tester, 'notify-new-event');
    await _tap(tester, 'notify-new-event-none');
    await _tap(tester, 'notify-summary');
    expect(store.saved, containsPair('planner.notifyMorning', 480));
    expect(store.saved, containsPair('planner.notifySummary', false));

    await _tap(tester, 'notify-on');
    await tester.pump(const Duration(seconds: 3));
    expect(system.waiting, isEmpty);
    expect(_key('notify-morning'), findsNothing);
    expect(store.saved, containsPair('planner.notify', false));
  });

  testWidgets('not allowed: Allow opens the system’s settings once it has said no', (tester) async {
    final system = FakeNotifications(says: false);
    await _open(tester, system);
    expect(system.asked, 1);
    await _tap(tester, 'notify-allow');
    expect((system.asked, system.settingsOpened), (1, 1));
  });

  testWidgets('where the system can’t hold them, it says so', (tester) async {
    await _open(tester, const NoNotifications());
    expect(_key('notify-unavailable'), findsOneWidget);
    expect(_key('notify-on'), findsNothing);
  });
}
