import 'dart:async';

import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart' as rec;
import 'package:vault/vault.dart' show nativePath;

// Recording and playing audio (internal 561): `record` and `audioplayers`, both on all five systems,
// behind interfaces (tests use fakes).

/// The microphone, recording to a file.
abstract interface class AudioRecorderPort {
  /// Whether the app may record; asks the user the first time.
  Future<bool> hasPermission();

  /// Records to [path] (AAC in an M4A, mono). [RecorderMissing] when the programs that do it aren't
  /// on this computer.
  Future<void> start(String path);

  /// Stops; the file's path, or null when nothing was recorded.
  Future<String?> stop();

  Future<void> dispose();
}

/// Linux records with `parecord` and `ffmpeg`, which the user installs.
final class RecorderMissing implements Exception {
  const RecorderMissing();
}

/// Plays an audio file; [positions] while it plays, [completions] when it reaches the end.
abstract interface class AudioPlayerPort {
  Stream<Duration> get positions;
  Stream<void> get completions;

  /// Loads [path]; its length (null: unknown).
  Future<Duration?> open(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> dispose();
}

typedef AudioPorts = ({AudioRecorderPort Function() recorder, AudioPlayerPort Function() player});

final audioPortsProvider = Provider<AudioPorts>(
  (ref) => (recorder: PackageRecorder.new, player: PackagePlayer.new),
);

final class PackageRecorder implements AudioRecorderPort {
  final _recorder = rec.AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start(String path) async {
    try {
      await _recorder.start(
        const rec.RecordConfig(encoder: rec.AudioEncoder.aacLc, bitRate: 64000, numChannels: 1),
        path: _native(path),
      );
    } on PlatformException catch (e) {
      // record_linux's words for a program that isn't there.
      if (e.message?.startsWith('Cannot run ') ?? false) throw const RecorderMissing();
      rethrow;
    }
  }

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}

final class PackagePlayer implements AudioPlayerPort {
  final _player = ap.AudioPlayer()..setReleaseMode(ap.ReleaseMode.stop);

  @override
  Stream<Duration> get positions => _player.onPositionChanged;

  @override
  Stream<void> get completions => _player.onPlayerComplete;

  @override
  Future<Duration?> open(String path) async {
    await _player.setSourceDeviceFile(_native(path), mimeType: audioMimeType(path));
    return _player.getDuration();
  }

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() => _player.dispose();
}

/// Media Foundation opens its files by Windows' own paths.
String _native(String path) => nativePath(path, windows: defaultTargetPlatform == TargetPlatform.windows);

/// The type of the audio file at [path], by its extension (iOS takes it over the file's own:
/// an MP3 said to be MP4 doesn't play); null when unknown (the system looks at the file).
String? audioMimeType(String path) => switch (path.substring(path.lastIndexOf('.') + 1).toLowerCase()) {
  'm4a' || 'mp4' => 'audio/mp4',
  'mp3' => 'audio/mpeg',
  'aac' => 'audio/aac',
  'wav' => 'audio/wav',
  'flac' => 'audio/flac',
  'ogg' => 'audio/ogg',
  'webm' => 'audio/webm',
  _ => null,
};
