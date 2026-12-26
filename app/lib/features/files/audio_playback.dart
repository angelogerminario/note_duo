import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../platform/audio.dart';

/// One audio file in a player, for the audio page (internal 1216): where it is, between the
/// player's reports too (they come a few times a second: the time since the last one), play and
/// pause, a seek, 15 seconds back or on; at the end it goes back to the start, paused.
final class AudioPlayback extends ChangeNotifier {
  AudioPlayback(this._player, {DateTime Function() now = DateTime.now}) : _now = now;

  final AudioPlayerPort _player;
  final DateTime Function() _now;
  final List<StreamSubscription<Object?>> _streams = [];

  Duration _length = Duration.zero;
  bool _ready = false, _playing = false, _disposed = false;
  Duration _reported = Duration.zero;
  DateTime _reportedAt = DateTime(0);

  /// How far 15 s back and on go.
  static const skipBy = Duration(seconds: 15);

  /// Whether a file is open (play and seek do nothing before).
  bool get isReady => _ready;
  bool get isPlaying => _playing;

  /// The file's length; zero when the player doesn't know it.
  Duration get length => _length;

  /// Where the player is.
  Duration get position {
    final at = _playing ? _reported + _now().difference(_reportedAt) : _reported;
    if (at < Duration.zero) return Duration.zero;
    return _length > Duration.zero && at > _length ? _length : at;
  }

  /// Opens the file at [path]; whether it can be played.
  Future<bool> open(String path) async {
    try {
      final length = await _player.open(path);
      if (_disposed) return false;
      _length = length ?? Duration.zero;
    } on Object {
      return false;
    }
    _report(Duration.zero);
    _streams
      ..add(
        // Only while playing: a paused player reports where it stopped (seeks set the time).
        _player.positions.listen((p) {
          if (_playing) _report(p);
        }),
      )
      ..add(
        _player.completions.listen((_) {
          _playing = false;
          _report(Duration.zero);
          notifyListeners();
          unawaited(_player.seek(Duration.zero));
        }),
      );
    _ready = true;
    notifyListeners();
    return true;
  }

  Future<void> play() async {
    if (!_ready || _playing) return;
    _report(position);
    _playing = true;
    notifyListeners();
    await _player.play();
  }

  Future<void> pause() async {
    if (!_playing) return;
    _report(position);
    _playing = false;
    notifyListeners();
    await _player.pause();
  }

  Future<void> toggle() => _playing ? pause() : play();

  /// Moves to [to], within the file (it keeps playing or paused).
  Future<void> seek(Duration to) async {
    if (!_ready) return;
    final at = to < Duration.zero ? Duration.zero : (_length > Duration.zero && to > _length ? _length : to);
    _report(at);
    notifyListeners();
    await _player.seek(at);
  }

  /// Moves [by] from where it is (negative: back).
  Future<void> skip(Duration by) => seek(position + by);

  void _report(Duration at) {
    _reported = at;
    _reportedAt = _now();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _streams) {
      unawaited(s.cancel());
    }
    unawaited(_player.dispose());
    super.dispose();
  }
}
