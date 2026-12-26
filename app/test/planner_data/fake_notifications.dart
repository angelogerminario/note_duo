import 'dart:async';

import 'package:note_duo/platform/notifications.dart';

/// The system's notifications in memory: what waits ([waiting]), how often it was handed a list
/// ([handed]) and asked ([asked]); it answers [says].
final class FakeNotifications implements Notifications {
  FakeNotifications({this.says = true, this.isAllowed = false});

  bool says, isAllowed;
  int handed = 0, asked = 0, settingsOpened = 0;
  List<Notice> waiting = const [];
  final _taps = StreamController<String>.broadcast();

  void tap(String payload) => _taps.add(payload);

  Notice named(String title) => waiting.firstWhere((n) => n.title == title);

  @override
  bool get available => true;

  @override
  Future<bool> allowed() async => isAllowed;

  @override
  Future<bool> ask() async {
    asked++;
    return isAllowed = says;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<void> schedule(List<Notice> notices) async {
    handed++;
    waiting = notices;
  }

  @override
  Stream<String> get taps => _taps.stream;
}
