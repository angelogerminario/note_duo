import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_updates.dart';
import 'window_chrome.dart';

/// Finds, downloads and installs newer versions of the app (internal 1608). The Mac's runner
/// answers on `noteduo/updates` with Sparkle (macos/Runner/Updates.swift); Windows and Linux update
/// themselves in Dart ([DesktopAppUpdates], internal 2000), and Android's download from there says when there
/// is one. What shows is the app's own.
///
/// - `start` (bool: look by itself once a day): whether this build can update itself.
/// - `automatic` (bool), `check`, `install` (download what was found), `cancel`, `restart`.
/// - From the runner: `state` {state, version?, build?, notes?, size?, checked?, …}
///   ([UpdateReport.of]).
abstract interface class AppUpdates {
  /// Whether this build can update itself; the first call also starts the daily look.
  Future<bool> start({required bool automatic});

  Future<void> setAutomatic(bool automatic);
  Future<void> check();

  /// Downloads what was found and makes it ready, or opens its download page ([UpdateReport.byHand]).
  Future<void> install();
  Future<void> cancel();

  /// Quits, installs what is ready and opens the app again.
  Future<void> restart();

  Stream<UpdateReport> get reports;
}

enum UpdateStage {
  /// Nothing known yet: no look since the app opened.
  idle,
  checking,
  current,
  found,
  loading,

  /// Downloaded; being checked and unpacked.
  preparing,
  ready,
  failed,
}

/// What the runner last said.
@immutable
final class UpdateReport {
  const UpdateReport(
    this.stage, {
    this.version = '',
    this.build = '',
    this.notes = '',
    this.size = 0,
    this.received = 0,
    this.checked,
    this.byHand = false,
    this.error = '',
    this.offline = false,
  });

  /// A `state` message; null when it isn't one this version knows.
  static UpdateReport? of(Object? message) {
    if (message is! Map) return null;
    final stage = UpdateStage.values.asNameMap()[message['state']];
    if (stage == null) return null;
    String text(String key) => switch (message[key]) {
      final String s => s,
      _ => '',
    };
    int number(String key) => switch (message[key]) {
      final int n => n,
      _ => 0,
    };
    final checked = number('checked');
    return UpdateReport(
      stage,
      version: text('version'),
      build: text('build'),
      notes: text('notes'),
      size: message['total'] == null ? number('size') : number('total'),
      received: number('received'),
      checked: checked == 0 ? null : DateTime.fromMillisecondsSinceEpoch(checked),
      error: text('error'),
      offline: message['offline'] == true,
    );
  }

  final UpdateStage stage;

  /// The newer version's name (`0.2.0`) and its build number, when there is one.
  final String version, build;

  /// What's new in it, a line each (`- …`).
  final String notes;

  /// Its download and how much of it is here, in bytes.
  final int size, received;

  /// The last look that got an answer.
  final DateTime? checked;

  /// The app can't replace itself where it is installed: the version is downloaded by hand.
  final bool byHand;

  /// What failed, in the system's words (for the log), and whether it was the connection.
  final String error;
  final bool offline;

  double get fraction => size <= 0 ? 0 : (received / size).clamp(0, 1).toDouble();
}

final appUpdatesProvider = Provider<AppUpdates>((ref) {
  final inDart = switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.linux => true,
    TargetPlatform.android => androidUpdates,
    _ => false,
  };
  if (inDart) {
    final updates = DesktopAppUpdates(closeWindow: () => ref.read(windowChromeProvider).close());
    ref.onDispose(updates.dispose);
    return updates;
  }
  if (defaultTargetPlatform != TargetPlatform.macOS) return const NoAppUpdates();
  final updates = ChannelAppUpdates();
  ref.onDispose(updates.dispose);
  return updates;
});

/// Where a store or the system updates the app, or nothing does yet.
final class NoAppUpdates implements AppUpdates {
  const NoAppUpdates();

  @override
  Future<bool> start({required bool automatic}) async => false;
  @override
  Future<void> setAutomatic(bool automatic) async {}
  @override
  Future<void> check() async {}
  @override
  Future<void> install() async {}
  @override
  Future<void> cancel() async {}
  @override
  Future<void> restart() async {}
  @override
  Stream<UpdateReport> get reports => const Stream.empty();
}

final class ChannelAppUpdates implements AppUpdates {
  ChannelAppUpdates() {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'state') return;
      if (UpdateReport.of(call.arguments) case final report?) _reports.add(report);
    });
  }

  static const _channel = MethodChannel('noteduo/updates');
  final _reports = StreamController<UpdateReport>.broadcast();

  Future<T?> _call<T>(String method, [Object? argument]) async {
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on MissingPluginException {
      return null; // a runner without the channel
    }
  }

  @override
  Future<bool> start({required bool automatic}) async => await _call<bool>('start', automatic) ?? false;
  @override
  Future<void> setAutomatic(bool automatic) => _call('automatic', automatic);
  @override
  Future<void> check() => _call('check');
  @override
  Future<void> install() => _call('install');
  @override
  Future<void> cancel() => _call('cancel');
  @override
  Future<void> restart() => _call('restart');
  @override
  Stream<UpdateReport> get reports => _reports.stream;

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_reports.close());
  }
}
