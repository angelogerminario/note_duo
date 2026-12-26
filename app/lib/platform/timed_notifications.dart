import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notifications.dart';

/// Shows a notification now.
typedef ShowNotice = Future<void> Function(Notice notice);

/// Notifications the app shows itself, each at its time while it runs: Linux's desktops show one
/// when told, and hold none for later (internal 1336).
final class TimedNotifications implements Notifications {
  TimedNotifications({required ShowNotice show, required this.taps, DateTime Function()? now})
    : _show = show,
      _now = now ?? DateTime.now;

  final ShowNotice _show;
  final DateTime Function() _now;
  var _waiting = <Notice>[];
  Timer? _next;

  /// A timer stands still while the computer sleeps: none runs longer than this, so a wake-up is
  /// noticed soon after.
  static const _step = Duration(minutes: 1);

  /// One later than this was slept through: an hour on it says nothing new.
  static const _late = Duration(hours: 1);

  @override
  final Stream<String> taps;

  @override
  bool get available => true;

  @override
  Future<bool> allowed() async => true;

  @override
  Future<bool> ask() async => true;

  @override
  Future<void> openSettings() async {}

  @override
  Future<void> schedule(List<Notice> notices) async {
    final now = _now();
    _waiting = [
      for (final n in notices)
        if (n.at.isAfter(now)) n,
    ]..sort((a, b) => a.at.compareTo(b.at));
    _wait();
  }

  void _wait() {
    _next?.cancel();
    if (_waiting.isEmpty) return;
    final wait = _waiting.first.at.difference(_now());
    _next = Timer(wait.isNegative ? Duration.zero : (wait < _step ? wait : _step), _tick);
  }

  void _tick() {
    final now = _now();
    while (_waiting.isNotEmpty && !_waiting.first.at.isAfter(now)) {
      final due = _waiting.removeAt(0);
      if (now.difference(due.at) < _late) unawaited(_show(due).catchError((Object _) {}));
    }
    _wait();
  }

  void dispose() => _next?.cancel();
}

/// [TimedNotifications] through the desktop's notification service (`org.freedesktop.Notifications`
/// on D-Bus, flutter_local_notifications). Without one (a bare window manager) nothing shows.
final class LinuxNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<String>();
  late final Future<bool?> _ready = _plugin.initialize(
    settings: const InitializationSettings(linux: LinuxInitializationSettings(defaultActionName: 'Open')),
    onDidReceiveNotificationResponse: (response) {
      final payload = response.payload;
      if (payload == null || payload.isEmpty || _taps.isClosed) return;
      unawaited(presentWindow());
      _taps.add(payload);
    },
  );

  late final notifications = TimedNotifications(show: _show, taps: _taps.stream);

  /// Whether this desktop reads marks (`<b>`) in a notification's text: most do.
  late final Future<bool> _marksUp = _plugin
      .resolvePlatformSpecificImplementation<LinuxFlutterLocalNotificationsPlugin>()!
      .getCapabilities()
      .then((can) => can.bodyMarkup);

  Future<void> _show(Notice n) async {
    await _ready;
    await _plugin.show(
      id: n.id,
      title: n.title,
      body: await _marksUp ? plainForMarkup(n.body) : n.body,
      payload: n.payload,
      notificationDetails: NotificationDetails(
        linux: LinuxNotificationDetails(
          icon: FilePathLinuxIcon('${File(Platform.resolvedExecutable).parent.path}/data/note_duo.png'),
          suppressSound: n.level == NoticeLevel.quiet,
          urgency: switch (n.level) {
            NoticeLevel.quiet => LinuxNotificationUrgency.low,
            NoticeLevel.normal => LinuxNotificationUrgency.normal,
            NoticeLevel.urgent => LinuxNotificationUrgency.critical,
          },
        ),
      ),
    );
  }

  void dispose() {
    notifications.dispose();
    unawaited(_taps.close());
  }
}

/// [text] as it is, for a desktop that reads marks in it: `a < b & c` would show cut, or not at all.
String plainForMarkup(String text) =>
    text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// Brings the app's window to the front (a notification clicked): Windows' and Linux's runners
/// answer; elsewhere the system does it.
Future<void> presentWindow() async {
  try {
    await const MethodChannel('noteduo/window').invokeMethod<void>('present');
  } on MissingPluginException {
    // The system's own.
  }
}
