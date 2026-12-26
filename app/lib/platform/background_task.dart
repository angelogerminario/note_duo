import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Dart side of the `background` channel (ios/Runner/AppDelegate.swift): work that should
// finish after the app leaves the screen (the git push), under a UIKit background task (iOS
// gives about 30 s instead of about 5).

abstract interface class BackgroundTasks {
  /// Whether files protected until the phone is unlocked can be read (iOS: false while
  /// locked); always true elsewhere.
  Future<bool> canReadFiles();

  /// Runs [work] and asks the system to let it finish; ends the task either way.
  Future<void> run(String name, Future<void> Function() work);
}

/// No background time to ask for (the Mac, tests): the work just runs.
final class PlainBackgroundTasks implements BackgroundTasks {
  const PlainBackgroundTasks();
  @override
  Future<bool> canReadFiles() async => true;
  @override
  Future<void> run(String name, Future<void> Function() work) => work();
}

/// iOS: `UIApplication.beginBackgroundTask` around the work.
final class ChannelBackgroundTasks implements BackgroundTasks {
  const ChannelBackgroundTasks();

  static const _channel = MethodChannel('noteduo/background');

  @override
  Future<bool> canReadFiles() async {
    try {
      return await _channel.invokeMethod<bool>('canReadFiles') ?? true;
    } on Exception {
      return true;
    }
  }

  @override
  Future<void> run(String name, Future<void> Function() work) async {
    int? task;
    try {
      task = await _channel.invokeMethod<int>('begin', name);
    } on Exception {
      // No channel: the work runs in the time iOS gives anyway.
    }
    try {
      await work();
    } finally {
      if (task != null) {
        await _channel.invokeMethod<void>('end', task).catchError((Object _) {});
      }
    }
  }
}

final backgroundTasksProvider = Provider<BackgroundTasks>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const ChannelBackgroundTasks()
      : const PlainBackgroundTasks(),
);
