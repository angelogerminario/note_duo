import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:timezone/timezone.dart' show TZDateTime;

/// Windows' plugin as it answers: no call to cancel every waiting notification (the platform's
/// default throws), each one by its id instead.
class _FakeWindows extends FlutterLocalNotificationsWindows {
  final waiting = <int>{};
  final cancelled = <int>[];

  @override
  Future<bool> initialize({
    required WindowsInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
  }) async => true;

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() async => null;

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async => [
    for (final id in waiting) PendingNotificationRequest(id, null, null, null),
  ];

  @override
  Future<void> cancel({required int id}) async {
    cancelled.add(id);
    waiting.remove(id);
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required TZDateTime scheduledDate,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
    WindowsNotificationDetails? notificationDetails,
  }) async {
    if (id == 13) throw StateError('Flutter Local Notifications must be initialized before use');
    waiting.add(id);
  }
}

void main() {
  test('on Windows, a new schedule replaces the waiting notifications; one that fails stops '
      'none after it', () async {
    final windows = _FakeWindows()..waiting.addAll({1, 2});
    FlutterLocalNotificationsPlatform.instance = windows;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final later = DateTime.now().add(const Duration(hours: 1));
    Notice notice(int id) =>
        Notice(id: id, at: later, level: NoticeLevel.normal, title: 'Due', body: '', payload: 'p$id');

    final notifications = LocalNotifications();
    await notifications.schedule([notice(3), notice(4)]);
    expect(windows.cancelled, unorderedEquals([1, 2]));
    expect(windows.waiting, {3, 4});

    await notifications.schedule([notice(13)]);
    await notifications.schedule([notice(5)]);
    expect(windows.waiting, {5});
  });
}
