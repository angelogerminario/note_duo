// Simulator only (scripts/test-ui.sh). The system's own notifications (internal 1290), through
// the plugin: what is handed over waits there, a new list replaces the old one, one comes when it
// is due. Provisional permission: the system asks nobody. No vault.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/platform/notifications.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('handed over, replaced, shown when due', (tester) async {
    final system = LocalNotifications(), plugin = FlutterLocalNotificationsPlugin();
    addTearDown(system.dispose);
    addTearDown(plugin.cancelAll);
    system.taps.listen((_) {});
    final ios = plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    await system.allowed(); // the plugin is ready
    await ios?.requestPermissions(alert: true, sound: true, provisional: true);
    Notice notice(int id, Duration after, {NoticeLevel level = NoticeLevel.urgent}) => Notice(
      id: id,
      at: DateTime.now().add(after),
      level: level,
      title: 'Notice $id',
      body: 'Body $id',
      payload: 'payload $id',
    );
    Future<Map<int, String?>> waiting() async => {
      for (final r in await plugin.pendingNotificationRequests()) r.id: r.payload,
    };

    await system.schedule([
      notice(1, const Duration(hours: 1)),
      notice(2, const Duration(days: 20), level: NoticeLevel.quiet),
      notice(3, -const Duration(minutes: 1)),
    ]);
    expect(await waiting(), {1: 'payload 1', 2: 'payload 2'}, reason: 'none in the past');
    await system.schedule([
      notice(4, const Duration(seconds: 4)),
      notice(2, const Duration(days: 20), level: NoticeLevel.normal),
    ]);
    expect(await waiting(), {4: 'payload 4', 2: 'payload 2'});
    for (var i = 0; i < 40 && (await waiting()).containsKey(4); i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(await waiting(), {2: 'payload 2'});
    // The system lists it as shown a moment after it stops waiting.
    var shown = await plugin.getActiveNotifications();
    for (var i = 0; i < 40 && !shown.any((n) => n.id == 4); i++) {
      await tester.pump(const Duration(milliseconds: 250));
      shown = await plugin.getActiveNotifications();
    }
    expect([for (final n in shown) (n.id, n.title, n.body)], contains((4, 'Notice 4', 'Body 4')));
    await system.schedule(const []);
    expect(await waiting(), isEmpty);
  });
}
