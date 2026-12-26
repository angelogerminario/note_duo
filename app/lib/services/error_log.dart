// Errors the app didn't catch, kept on this device (internal 201): a Dart error never
// crashes the app, so iOS's crash reports (TestFlight, Xcode's Organizer) don't see it.
// Nothing leaves the device: Settings › About › Error Log shows it, to copy.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_build.dart';
import 'app_directories.dart';

/// The log: one entry per error, newest last, each starting with [ErrorLog.marker]; its
/// [text] in memory, saved to [path] after each change.
final class ErrorLog {
  ErrorLog._(
    this.path,
    String text, {
    required this.maxLength,
    required this.build,
    DateTime Function()? clock,
  }) : text = ValueNotifier(text),
       _clock = clock ?? DateTime.now;

  /// A log kept in memory only (widget tests).
  ErrorLog.memory({
    int maxLength = defaultMaxLength,
    String Function() build = describeBuild,
    DateTime Function()? clock,
  }) : this._(null, '', maxLength: maxLength, build: build, clock: clock);

  /// The log saved at [path], with what it already holds.
  static Future<ErrorLog> open(
    String path, {
    int maxLength = defaultMaxLength,
    String Function() build = describeBuild,
    DateTime Function()? clock,
  }) async {
    final file = File(path);
    var text = '';
    try {
      if (await file.exists()) text = await file.readAsString();
    } on Object {
      // Unreadable: it starts again.
    }
    return ErrorLog._(path, text, maxLength: maxLength, build: build, clock: clock);
  }

  static const marker = '=== ';
  static const defaultMaxLength = 256 * 1024;

  /// Lines of a stack kept per entry.
  static const stackLines = 40;

  final String? path;

  /// Past this length the oldest entries go, down to half of it.
  final int maxLength;
  final String Function() build;
  final DateTime Function() _clock;

  /// The log's text, empty when there is none. It changes after [record] returns (never
  /// while a frame is being built), and once [flushed] completes it is saved.
  final ValueNotifier<String> text;
  Future<void> _tail = Future.value();
  String? _last;

  /// Completes once every change so far is in [text] and saved.
  Future<void> get flushed => _tail;

  /// Appends [error]; the same error again right after is left out (an error in a build
  /// repeats every frame).
  Future<void> record(Object error, StackTrace? stack, {String? context}) {
    final message = '$error';
    if (message == _last) return _tail;
    _last = message;
    final lines = '$stack'.trimRight().split('\n').take(stackLines).join('\n');
    final entry = StringBuffer()
      ..writeln('$marker${_clock().toUtc().toIso8601String()} · ${build()}')
      ..writeln(context == null ? message : '$context: $message');
    if (stack != null && lines.isNotEmpty) entry.writeln(lines);
    return _change((text) {
      final next = '$text$entry';
      return next.length > maxLength ? _trimmed(next) : next;
    });
  }

  /// How many entries [text] holds.
  static int count(String text) => text.isEmpty ? 0 : '\n$text'.split('\n$marker').length - 1;

  Future<void> clear() {
    _last = null;
    return _change((_) => '');
  }

  String _trimmed(String text) {
    final from = text.length - maxLength ~/ 2;
    final next = text.indexOf('\n$marker', from < 0 ? 0 : from);
    return next < 0 ? '' : text.substring(next + 1);
  }

  Future<void> _change(String Function(String text) next) {
    final result = _tail.then((_) async {
      final value = next(text.value);
      text.value = value;
      final path = this.path;
      if (path == null) return;
      final file = File(path);
      if (value.isEmpty) {
        if (await file.exists()) await file.delete();
      } else {
        await file.parent.create(recursive: true);
        await file.writeAsString(value, flush: true);
      }
    });
    _tail = result.then((_) {}, onError: (Object _) {});
    return _tail;
  }

  /// Catches what the app doesn't: framework errors (still shown as before) and errors no
  /// zone handled (still reported to the engine).
  void install() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      unawaited(record(details.exception, details.stack, context: details.context?.toDescription()));
    };
    final platform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(record(error, stack));
      return platform?.call(error, stack) ?? false;
    };
  }
}

final errorLogProvider = FutureProvider<ErrorLog>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return ErrorLog.open('${dirs.support}/errors.log');
});

/// The log's text as it changes.
final errorLogTextProvider = FutureProvider.autoDispose<String>((ref) async {
  final log = await ref.watch(errorLogProvider.future);
  void changed() => ref.invalidateSelf();
  log.text.addListener(changed);
  ref.onDispose(() => log.text.removeListener(changed));
  return log.text.value;
});
