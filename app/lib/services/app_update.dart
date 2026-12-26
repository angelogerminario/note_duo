import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/app_updates.dart';
import 'app_build.dart';
import 'device_preferences.dart';
import 'error_log.dart';

export '../platform/app_updates.dart' show UpdateReport, UpdateStage;

/// Settings › About › Check for Updates: whether the app looks by itself, at most once a day.
final checkForUpdates = Preference<bool>('updates.check', (saved) => saved != false);

/// The version made ready last: once the app runs as it, it says so once ([AppUpdate.updated]).
final _awaited = Preference<Map<String, Object?>?>('updates.awaited', Saved.map);

/// This build's number, compared with the one awaited; tests give their own.
final ownBuildProvider = Provider<String>((ref) => buildStamp);

/// The app's own updates, for the sidebar's row, Settings › About and the notice after one.
@immutable
final class AppUpdate {
  const AppUpdate({this.supported = false, this.report = const UpdateReport(UpdateStage.idle), this.updated});

  /// Whether this build can update itself; nothing of updates shows where it can't.
  final bool supported;
  final UpdateReport report;

  /// The version just installed, until its notice was shown.
  final ({String version, String notes})? updated;

  AppUpdate copyWith({bool? supported, UpdateReport? report}) =>
      AppUpdate(supported: supported ?? this.supported, report: report ?? this.report, updated: updated);
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdate>(AppUpdateNotifier.new);

class AppUpdateNotifier extends Notifier<AppUpdate> {
  AppUpdates get _updates => ref.read(appUpdatesProvider);
  DevicePreferencesNotifier get _preferences => ref.read(devicePreferencesProvider.notifier);

  @override
  AppUpdate build() {
    final reports = ref.watch(appUpdatesProvider).reports.listen(_heard);
    ref.onDispose(reports.cancel);
    unawaited(_start());
    return const AppUpdate();
  }

  Future<void> _start() async {
    final preferences = await ref.read(devicePreferencesProvider.future);
    if (!ref.mounted) return;
    final own = ref.read(ownBuildProvider);
    if (preferences.get(_awaited) case final awaited? when own.isNotEmpty) {
      final build = '${awaited['build']}';
      if (build == own) {
        state = AppUpdate(
          supported: state.supported,
          report: state.report,
          updated: (version: '${awaited['version'] ?? ''}', notes: '${awaited['notes'] ?? ''}'),
        );
      }
      // Installed (this one, or a newer one put there by hand): nothing left to wait for. Build numbers
      // are times of the same length, so their text sorts as they do.
      if (build.compareTo(own) <= 0) unawaited(_preferences.set(_awaited, null));
    }
    final supported = await _updates.start(automatic: preferences.get(checkForUpdates));
    if (ref.mounted) state = state.copyWith(supported: supported);
  }

  void _heard(UpdateReport report) {
    state = state.copyWith(report: report);
    if (report.stage == UpdateStage.ready) {
      // Now: it also installs when the app quits, with no Restart pressed.
      unawaited(
        _preferences.set(_awaited, {'build': report.build, 'version': report.version, 'notes': report.notes}),
      );
    }
    if (report.stage == UpdateStage.failed && !report.offline) {
      ref
          .read(errorLogProvider.future)
          .then((log) => log.record(report.error, null, context: 'Updates'))
          .ignore();
    }
  }

  Future<void> check() => _updates.check();
  Future<void> install() => _updates.install();
  Future<void> cancel() => _updates.cancel();

  /// Quits into the new version; the notes are written as on any quit.
  Future<void> restart() async {
    await _preferences.flush();
    await _updates.restart();
  }

  Future<void> setAutomatic(bool automatic) async {
    await _updates.setAutomatic(automatic);
    await _preferences.set(checkForUpdates, automatic);
  }

  /// The notice of the version just installed was shown.
  void told() => state = AppUpdate(supported: state.supported, report: state.report);
}
