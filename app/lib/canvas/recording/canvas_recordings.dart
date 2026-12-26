import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../platform/audio.dart';
import '../document/canvas_document.dart';
import 'recorded_places.dart';
import 'recording_files.dart';

export 'recorded_places.dart';

/// Why a recording didn't start or wasn't kept, in words for the user.
enum RecordingProblem {
  microphone('Note Duo can’t use the microphone. Allow it in Settings.'),
  programs('Recording needs ffmpeg and parecord. Install them and try again.'),
  failed('The recording couldn’t start.'),
  notSaved('The recording couldn’t be saved.'),
  notPlayed('This recording can’t be played.');

  const RecordingProblem(this.message);
  final String message;
}

/// A canvas's recordings (CANVAS.md §4 "Recordings"): one recording at a time, its audio saved in the
/// attachment folder and its card added when it stops (one undo step); strokes and text cards made
/// meanwhile keep when ([CanvasDocument.recordingClock]). One recording open in the player: its
/// strokes and text cards come to full strength as it reaches them ([strength], repainted on
/// [frames]). One per open canvas (`canvasRecordingsProvider`).
class CanvasRecordings extends ChangeNotifier {
  CanvasRecordings({
    required this.document,
    required AudioPorts ports,
    required this.files,
    DateTime Function()? now,
  }) : _ports = ports,
       _now = now ?? DateTime.now;

  final CanvasDocument document;
  final RecordingFiles files;
  final AudioPorts _ports;
  final DateTime Function() _now;

  /// How strong a stroke not reached yet is drawn, and how long one reached takes to come to
  /// full strength.
  static const faint = 0.2;
  static const fadeMs = 400;

  /// The card a recording on its way to the vault gets, when nothing was written in it.
  static const cardSize = CanvasSize(320, 120);

  RecordingProblem? _problem;

  /// The last thing that went wrong; the bar says it until it is closed ([dismissProblem]).
  RecordingProblem? get problem => _problem;

  void dismissProblem() {
    if (_problem == null) return;
    _problem = null;
    notifyListeners();
  }

  void _fail(RecordingProblem problem) {
    _problem = problem;
    notifyListeners();
  }

  // ── Recording ───────────────────────────────────────────────────────────────────────────

  AudioRecorderPort? _recorder;
  String? _recording;
  String? _file;
  DateTime? _startedAt;
  CanvasPoint _center = const CanvasPoint(0, 0);
  bool _busy = false;

  bool get isRecording => _recording != null;

  /// Starting or saving: the record button waits.
  bool get isBusy => _busy;

  /// How long the recording going on has run.
  Duration get elapsed => _startedAt == null ? Duration.zero : _now().difference(_startedAt!);

  RecordedAt? _clock() => _recording == null ? null : RecordedAt(_recording!, elapsed.inMilliseconds);

  /// Starts recording (the player closes); its card goes by what is written meanwhile, or at
  /// [center] (the view's) when nothing is. False when it couldn't start ([problem]).
  Future<bool> start({required CanvasPoint center}) async {
    if (_recording != null || _busy || !document.canEdit) return false;
    _busy = true;
    notifyListeners();
    await close();
    final recorder = _ports.recorder();
    try {
      if (!await recorder.hasPermission()) {
        await recorder.dispose();
        _busy = false;
        _fail(RecordingProblem.microphone);
        return false;
      }
      final id = CanvasId.make();
      final file = await files.scratch('recording-$id.m4a');
      await recorder.start(file);
      _recorder = recorder;
      _recording = id;
      _file = file;
      _center = center;
      _startedAt = _now();
      document.recordingClock = _clock;
      _busy = false;
      notifyListeners();
      return true;
    } on Object catch (e) {
      await recorder.dispose();
      _busy = false;
      _fail(e is RecorderMissing ? RecordingProblem.programs : RecordingProblem.failed);
      return false;
    }
  }

  /// Stops the recording, keeps its audio in the vault and adds its card (one undo step):
  /// above what was written during it, or at the view's center. The card's file; null when
  /// nothing was kept.
  Future<VaultPath?> stop() async {
    final recorder = _recorder, id = _recording, startedAt = _startedAt;
    if (recorder == null || id == null || startedAt == null) return null;
    _busy = true;
    if (identical(document.recordingClock, _clock)) document.recordingClock = null;
    _recording = _recorder = _startedAt = null;
    notifyListeners();
    try {
      final file = await recorder.stop() ?? _file;
      await recorder.dispose();
      if (file == null) throw StateError('no file');
      final saved = await files.keep(file, recordingName(startedAt), beside: document.path);
      if (document.canEdit) {
        document.apply(
          (doc) => doc.add(CanvasNode(id: id, content: FileContent(saved.value), frame: _place(doc, id))),
        );
      }
      return saved;
    } on Object {
      _fail(RecordingProblem.notSaved);
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// The card's frame: over the top-left of what recording [id] wrote, else at the center.
  CanvasRect _place(CanvasDoc doc, String id) {
    final bounds = recordedBounds(doc, id);
    if (bounds == null) {
      return CanvasRect(
        _center.x - cardSize.width / 2,
        _center.y - cardSize.height / 2,
        cardSize.width,
        cardSize.height,
      );
    }
    const gap = 24.0;
    return CanvasRect(bounds.left, bounds.top - gap - cardSize.height, cardSize.width, cardSize.height);
  }

  // ── Playing ─────────────────────────────────────────────────────────────────────────────

  AudioPlayerPort? _player;
  String? _open;
  Duration _length = Duration.zero;
  bool _playing = false, _ended = false;
  int _reported = 0;
  DateTime _reportedAt = DateTime(0);
  final List<StreamSubscription<Object?>> _streams = [];
  Ticker? _ticker;

  /// Ticks each frame while playing: what [strength] depends on.
  final ChangeNotifier frames = _Frames();

  /// The canvas closed: a player's late report or an `await` coming back changes nothing.
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// Whether its bar shows over the board (`RecordingBar`).
  bool get showsBar => _problem != null || isRecording || _open != null;

  /// The recording card open in the player; null: none.
  String? get openRecording => _open;
  bool get isPlaying => _playing;
  Duration get length => _length;

  /// Where the player is, in milliseconds (between the player's reports: the time since).
  int get positionMs {
    final at = _playing ? _reported + _now().difference(_reportedAt).inMilliseconds : _reported;
    final end = _length.inMilliseconds;
    return end > 0 ? at.clamp(0, end) : math.max(0, at);
  }

  /// How strong something written at [at] is drawn now: full when it isn't of the recording
  /// open in the player; else faint until the player reaches it, then coming to full.
  double strength(RecordedAt? at) {
    final open = _open;
    if (open == null || at == null || at.recording != open || _ended) return 1;
    final since = positionMs - at.ms;
    if (since < 0) return faint;
    return math.min(1, faint + (1 - faint) * since / fadeMs);
  }

  /// Plays recording card [id] from where it was (opening it in the player; from the start
  /// once it has ended).
  Future<void> play(String id) async {
    if (_recording != null) return;
    if (_open != id && !await _openPlayer(id)) return;
    if (_disposed) return;
    final end = _length.inMilliseconds;
    if (_ended || (end > 0 && _reported >= end)) {
      _report(0);
      await _player?.seek(Duration.zero);
    }
    _report(_reported);
    _playing = true;
    _tick();
    notifyListeners();
    await _player?.play();
  }

  Future<bool> _openPlayer(String id) async {
    await close();
    final path = switch (document.doc?.node(id)?.content) {
      FileContent(:final path) when VaultPath(path).kind == VaultItemKind.audio => VaultPath(path),
      _ => null,
    };
    if (path == null) return false;
    final player = _ports.player();
    try {
      final length = await player.open(await files.playable(path));
      if (_disposed) {
        await player.dispose();
        return false;
      }
      _player = player;
      _open = id;
      _length = length ?? Duration.zero;
      _report(0);
      _streams
        ..add(
          // Only while playing: a stopped player reports its start (seeks set the time).
          player.positions.listen((p) {
            if (_playing) _report(p.inMilliseconds);
          }),
        )
        ..add(
          player.completions.listen((_) {
            _report(_length.inMilliseconds, ended: true);
            _playing = false;
            _tick();
            notifyListeners();
          }),
        );
      return true;
    } on Object {
      await player.dispose();
      _fail(RecordingProblem.notPlayed);
      return false;
    }
  }

  void _report(int ms, {bool ended = false}) {
    _ended = ended;
    _reported = ms;
    _reportedAt = _now();
  }

  Future<void> pause() async {
    if (!_playing) return;
    _report(positionMs);
    _playing = false;
    _tick();
    notifyListeners();
    await _player?.pause();
  }

  Future<void> toggle() => _playing ? pause() : play(_open!);

  /// Moves the player to [ms] (it keeps playing or paused).
  Future<void> seek(int ms) async {
    if (_player == null) return;
    _report(_length > Duration.zero ? ms.clamp(0, _length.inMilliseconds) : math.max(0, ms));
    frames.notifyListeners();
    notifyListeners();
    await _player?.seek(Duration(milliseconds: _reported));
  }

  /// Closes the player: everything is drawn at full strength again.
  Future<void> close() async {
    final player = _player;
    if (player == null) return;
    for (final s in _streams) {
      unawaited(s.cancel());
    }
    _streams.clear();
    _player = null;
    _open = null;
    _playing = _ended = false;
    _reported = 0;
    _length = Duration.zero;
    _tick();
    frames.notifyListeners();
    notifyListeners();
    await player.dispose();
  }

  /// Runs the frame ticker while playing.
  void _tick() {
    if (_disposed) return;
    if (_playing) {
      (_ticker ??= Ticker((_) => frames.notifyListeners(), debugLabel: 'recording'))
        ..stop()
        ..start();
    } else {
      _ticker?.stop();
      frames.notifyListeners(); // the last frame: where it stopped (all full at the end)
    }
  }

  @override
  void dispose() {
    _ticker?.stop();
    _disposed = true;
    if (identical(document.recordingClock, _clock)) document.recordingClock = null;
    final recorder = _recorder;
    _recorder = _recording = null;
    if (recorder != null) unawaited(recorder.dispose());
    unawaited(close());
    _ticker?.dispose();
    frames.dispose();
    super.dispose();
  }
}

/// [CanvasRecordings.frames]: quiet once disposed.
class _Frames extends ChangeNotifier {
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
