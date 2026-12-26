import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import 'timed_notifications.dart';

/// How a notification comes: without a sound, with one, or with one even in a Focus (iOS's
/// Time Sensitive).
enum NoticeLevel { quiet, normal, urgent }

/// A notification for the system to show [at] a time, the app closed or not. [payload] comes
/// back when it is tapped.
@immutable
final class Notice {
  const Notice({
    required this.id,
    required this.at,
    required this.level,
    required this.title,
    required this.body,
    required this.payload,
  });

  /// 31 bits (Android's int).
  final int id;
  final DateTime at;
  final NoticeLevel level;
  final String title, body, payload;
}

/// The system's notifications, scheduled ahead (internal 1289); on Linux, which holds none, shown
/// by the app while it runs (`TimedNotifications`). `NoNotifications` in tests.
abstract interface class Notifications {
  bool get available;

  /// Whether the user lets the app notify.
  Future<bool> allowed();

  /// The system's question (once: it answers as before when asked again); what was answered.
  Future<bool> ask();

  /// Where it is allowed afterwards: the app's notifications in the system's settings.
  Future<void> openSettings();

  /// [notices] waiting in place of those that were.
  Future<void> schedule(List<Notice> notices);

  /// The payload of each notification tapped, the one that opened the app first.
  Stream<String> get taps;
}

final notificationsProvider = Provider<Notifications>((ref) {
  if (kIsWeb) return const NoNotifications();
  if (defaultTargetPlatform == TargetPlatform.linux) {
    final linux = LinuxNotifications();
    ref.onDispose(linux.dispose);
    return linux.notifications;
  }
  final host = LocalNotifications();
  ref.onDispose(host.dispose);
  return host;
});

final class NoNotifications implements Notifications {
  const NoNotifications();

  @override
  bool get available => false;

  @override
  Future<bool> allowed() async => false;

  @override
  Future<bool> ask() async => false;

  @override
  Future<void> openSettings() async {}

  @override
  Future<void> schedule(List<Notice> notices) async {}

  @override
  Stream<String> get taps => const Stream.empty();
}

/// The systems' own schedules, through `flutter_local_notifications`.
final class LocalNotifications implements Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  late final _taps = StreamController<String>(onListen: () => unawaited(_ready));

  /// One schedule after another: a list replaced never meets the next one halfway.
  Future<void> _scheduling = Future.value();

  late final Future<void> _ready = _start();

  void dispose() => unawaited(_taps.close());

  void _tapped(String? payload) {
    if (payload == null || payload.isEmpty || _taps.isClosed) return;
    if (defaultTargetPlatform == TargetPlatform.windows) unawaited(presentWindow());
    _taps.add(payload);
  }

  Future<void> _start() async {
    // Asked for later, when there is something to notify.
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: darwin,
        macOS: darwin,
        windows: WindowsInitializationSettings(
          appName: 'Note Duo',
          appUserModelId: 'AngeloGerminario.NoteDuo',
          guid: 'b0d5a3a6-6a43-4e0e-9d0c-5f2f8b1f7c11',
        ),
      ),
      onDidReceiveNotificationResponse: (response) => _tapped(response.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _tapped(launch?.notificationResponse?.payload);
  }

  @override
  bool get available => true;

  @override
  Stream<String> get taps => _taps.stream;

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin.resolvePlatformSpecificImplementation();
  MacOSFlutterLocalNotificationsPlugin? get _mac => _plugin.resolvePlatformSpecificImplementation();
  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation();

  /// [call]'s answer; [otherwise] when the system has no such call or it fails.
  Future<T> _safe<T>(Future<T?> Function() call, T otherwise) async {
    try {
      await _ready;
      return await call() ?? otherwise;
    } on Object {
      // A system without the call, a plugin not ready (Windows' says so with a StateError): one
      // failure never stops the schedules after it, which wait on this one.
      return otherwise;
    }
  }

  @override
  Future<bool> allowed() => _safe(
    () async => switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (await _ios?.checkPermissions())?.isEnabled,
      TargetPlatform.macOS => (await _mac?.checkPermissions())?.isEnabled,
      TargetPlatform.android => await _android?.areNotificationsEnabled(),
      _ => true,
    },
    false,
  );

  @override
  Future<bool> ask() => _safe(
    () async => switch (defaultTargetPlatform) {
      TargetPlatform.iOS => await _ios?.requestPermissions(alert: true, sound: true),
      TargetPlatform.macOS => await _mac?.requestPermissions(alert: true, sound: true),
      TargetPlatform.android => await _android?.requestNotificationsPermission(),
      _ => true,
    },
    false,
  );

  @override
  Future<void> openSettings() async {
    await _safe(_plugin.openAppNotificationSettings, false);
  }

  @override
  Future<void> schedule(List<Notice> notices) => _scheduling = _scheduling.then((_) async {
    await _safe(() async {
      await _replace(notices);
      return true;
    }, false);
  });

  Future<void> _replace(List<Notice> notices) async {
    // To the minute, where Android lets the app (a calendar may); about then otherwise.
    final exact = await _android?.canScheduleExactNotifications() ?? true;
    await _cancelWaiting();
    for (final n in notices) {
      // Due while the others were being handed over: the system takes none in the past.
      if (!n.at.isAfter(DateTime.now())) continue;
      await _plugin.zonedSchedule(
        id: n.id,
        // The instant itself: no table of time zones needed.
        scheduledDate: tz.TZDateTime.from(n.at, tz.UTC),
        notificationDetails: _details(n.level),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        title: n.title,
        body: n.body,
        payload: n.payload,
      );
    }
  }

  /// Every notification not shown yet. Windows' plugin has no call for them all (it throws), so
  /// there each goes by its id (internal 1348); those already shown stay.
  Future<void> _cancelWaiting() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return _plugin.cancelAllPendingNotifications();
    for (final waiting in await _plugin.pendingNotificationRequests()) {
      await _plugin.cancel(id: waiting.id);
    }
  }

  static NotificationDetails _details(NoticeLevel level) {
    final darwin = DarwinNotificationDetails(
      presentSound: level != NoticeLevel.quiet,
      interruptionLevel: switch (level) {
        NoticeLevel.quiet => InterruptionLevel.passive,
        NoticeLevel.normal => InterruptionLevel.active,
        NoticeLevel.urgent => InterruptionLevel.timeSensitive,
      },
    );
    return NotificationDetails(
      iOS: darwin,
      macOS: darwin,
      // Android's channels: each with its own switch in the system's settings.
      android: switch (level) {
        NoticeLevel.quiet => const AndroidNotificationDetails(
          'quiet',
          'Quiet',
          channelDescription: 'Morning summary and silent notifications',
          importance: Importance.low,
          priority: Priority.low,
          playSound: false,
          enableVibration: false,
        ),
        NoticeLevel.normal => const AndroidNotificationDetails(
          'normal',
          'Normal',
          channelDescription: 'All-day events and flagged to-dos',
        ),
        NoticeLevel.urgent => const AndroidNotificationDetails(
          'urgent',
          'Urgent',
          channelDescription: 'Events with a time and urgent to-dos',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      },
      windows: WindowsNotificationDetails(
        scenario: level == NoticeLevel.urgent ? WindowsNotificationScenario.urgent : null,
        audio: level == NoticeLevel.quiet ? WindowsNotificationAudio.silent() : null,
      ),
    );
  }
}
