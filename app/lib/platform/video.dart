import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'audio.dart';

/// Plays a video file: what an audio player does, and its picture. `video_player` on iOS, the Mac
/// and Android, `video_player_win` on Windows; Linux has none ([open] fails there). Tests use a
/// fake.
abstract interface class VideoPlayerPort implements AudioPlayerPort {
  /// The picture's width and height, turned as it is shown; once open.
  Size get size;

  /// The picture; once open.
  Widget view();
}

final videoPlayerProvider = Provider<VideoPlayerPort Function()>((ref) => PackageVideoPlayer.new);

final class PackageVideoPlayer implements VideoPlayerPort {
  VideoPlayerController? _controller;
  final _positions = StreamController<Duration>.broadcast();
  final _completions = StreamController<void>.broadcast();
  bool _completed = false;

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Stream<void> get completions => _completions.stream;

  @override
  Size get size => _controller?.value.size ?? Size.zero;

  @override
  Widget view() => switch (_controller) {
    final controller? => VideoPlayer(controller),
    null => const SizedBox.shrink(),
  };

  @override
  Future<Duration?> open(String path) async {
    final controller = _controller = VideoPlayerController.file(File(path));
    await controller.initialize();
    if (!_positions.isClosed) controller.addListener(_tell);
    return controller.value.duration;
  }

  void _tell() {
    final value = _controller!.value;
    if (value.isCompleted && !_completed) _completions.add(null);
    if (!value.isCompleted && value.isPlaying) _positions.add(value.position);
    _completed = value.isCompleted;
  }

  @override
  Future<void> play() async => _controller?.play();

  @override
  Future<void> pause() async => _controller?.pause();

  @override
  Future<void> seek(Duration position) async => _controller?.seekTo(position);

  @override
  Future<void> dispose() async {
    _controller?.removeListener(_tell);
    unawaited(_positions.close());
    unawaited(_completions.close());
    await _controller?.dispose();
  }
}
