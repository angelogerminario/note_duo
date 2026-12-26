import 'dart:async';

import 'package:note_duo/canvas/recording/recording_files.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:vault/vault.dart';

// Recordings' fakes: no microphone, no speaker, no files on the device.

final class FakeRecorder implements AudioRecorderPort {
  FakeRecorder({this.allowed = true});

  bool allowed;

  /// What [start] throws.
  Exception? failure;
  String? path;
  bool stopped = false, disposed = false;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<void> start(String path) async {
    if (failure case final failure?) throw failure;
    this.path = path;
  }

  @override
  Future<String?> stop() async {
    stopped = true;
    return path;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

class FakePlayer implements AudioPlayerPort {
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _completions = StreamController<void>.broadcast(sync: true);
  String? opened;
  Duration length = const Duration(seconds: 10);
  bool playing = false, disposed = false;
  final sought = <Duration>[];

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Stream<void> get completions => _completions.stream;

  void report(Duration at) => _positions.add(at);

  void complete() {
    playing = false;
    _completions.add(null);
  }

  /// When set, [open] fails with it (a file the player can't read).
  Exception? failOpen;

  @override
  Future<Duration?> open(String path) async {
    if (failOpen case final error?) throw error;
    opened = path;
    return length;
  }

  @override
  Future<void> play() async => playing = true;

  @override
  Future<void> pause() async => playing = false;

  @override
  Future<void> seek(Duration position) async => sought.add(position);

  @override
  Future<void> dispose() async => disposed = true;
}

/// Recordings kept in `Attachments/`, played from `/play/…`.
final class FakeRecordingFiles implements RecordingFiles {
  final kept = <(String, String)>[];

  @override
  Future<String> scratch(String name) async => '/scratch/$name';

  @override
  Future<VaultPath> keep(String file, String name, {required VaultPath beside}) async {
    kept.add((file, name));
    return VaultPath('Attachments/$name');
  }

  @override
  Future<String> playable(VaultPath path) async => '/play/${path.value}';
}
