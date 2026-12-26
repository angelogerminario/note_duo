// Recordings on the simulator (with `--dart-define=SHOTS=true`, a picture of each step: `SHOT:<name>`):
// the test vault's recording (a synthesized voice, mock handwriting timed to it) played by the real
// player, its ink coming back as it is heard; a tap on a word jumps there; then a recording made on the
// board, kept in the vault with its card. The microphone is a fake writing a copy of the test vault's
// audio (no permission prompt); `--dart-define=REAL_MIC=true` records with the real one (grant it first:
// `xcrun simctl privacy <sim> grant microphone com.angelogerminario.noteduo`). Files in memory. Then the
// recording's own page: the real player and the waveform read from the file (internal 1216).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/recording/canvas_recordings.dart';
import 'package:note_duo/design/waveform_view.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/services/test_vault.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../test/shell/support.dart';
import '../support.dart';

const _realMic = bool.fromEnvironment('REAL_MIC');
const _audio = 'Demo/Files/Recording 20261126090000.m4a';

/// A microphone that "records" [bytes] to the file it is given.
final class _CopyRecorder implements AudioRecorderPort {
  _CopyRecorder(this.bytes);

  final Uint8List bytes;
  String? _path;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start(String path) async => _path = path;

  @override
  Future<String?> stop() async {
    await File(_path!).writeAsBytes(bytes, flush: true);
    return _path;
  }

  @override
  Future<void> dispose() async {}
}

Future<void> _wait(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the test vault’s recording plays its ink back; a word jumps there; a new one is kept', (
    t,
  ) async {
    final demo = await loadTestVault();
    final audio = demo[_audio]!;
    final host = await hostWith({'Demo/Recording.canvas': utf8.decode(demo['Demo/Recording.canvas']!)});
    final fs = host.files['a']!;
    await fs.createFolder('Demo/Files');
    await fs.write(_audio, audio);
    await pumpNoteDuo(
      t,
      host,
      alphaOpen(),
      overrides: [
        if (!_realMic)
          audioPortsProvider.overrideWithValue((
            recorder: () => _CopyRecorder(audio),
            player: PackagePlayer.new,
          )),
      ],
    );
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(CanvasDestination(VaultPath('Demo/Recording.canvas')));
    await t.pumpAndSettle();
    final board = t.state<CanvasBoardState>(find.byType(CanvasBoard));
    final recordings = board.widget.recordings!;
    CanvasDoc doc() => board.widget.document.doc!;
    final strokes = doc().nodes.map((n) => n.ink).nonNulls.single.strokes;
    expect(strokes.every((s) => s.recorded?.recording == 'talk'), isTrue);
    await shot(t, 'recording-demo');

    // ▶ on the card: the real player.
    await t.tapAt(t.getCenter(find.byKey(const ValueKey('audio-play-talk'))));
    await _wait(t, 3000);
    // ignore: avoid_print
    print('PLAYING: ${recordings.isPlaying} at ${recordings.positionMs} of ${recordings.length}');
    expect(recordings.isPlaying, isTrue);
    expect(recordings.length.inMilliseconds, closeTo(8918, 200));
    expect(recordings.positionMs, greaterThan(1500));
    expect(recordings.strength(strokes.first.recorded), 1.0);
    expect(recordings.strength(strokes.last.recorded), CanvasRecordings.faint);
    await shot(t, 'recording-playing');

    // A tap on the last word (bread): the player jumps there.
    final last = doc().nodes.firstWhere((n) => n.isInk);
    final placed = last.ink!.placement(last.frame).strokeToCanvas(strokes.last);
    final p = board.viewport.toScreen(Offset(placed.points[0], placed.points[1]));
    await t.tapAt(t.getTopLeft(find.byType(CanvasBoard)) + p);
    await _wait(t, 300);
    expect(recordings.positionMs, greaterThanOrEqualTo(strokes.last.recorded!.ms));
    await shot(t, 'recording-jumped');
    await _wait(t, 3000);
    expect(recordings.isPlaying, isFalse, reason: 'played to its end');
    expect(recordings.strength(strokes.last.recorded), 1.0);
    await t.tap(find.byKey(const Key('player-close')));
    await _wait(t, 500);

    // A new recording: the record button (a phone's under ＋), a stroke, stop.
    if (find.byKey(const Key('canvas-record')).evaluate().isEmpty) {
      await t.tap(find.byKey(const Key('canvas-add-menu')));
      await _wait(t, 600);
    }
    await t.tap(find.byKey(const Key('canvas-record')));
    await _wait(t, 1000);
    expect(recordings.isRecording, isTrue, reason: '${recordings.problem}');
    await shot(t, 'recording-recording');
    await t.tap(find.byKey(const Key('canvas-tool-pen')));
    await _wait(t, 300);
    final from = t.getTopLeft(find.byType(CanvasBoard)) + board.viewport.toScreen(const Offset(380, 330));
    final g = await t.startGesture(from);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(from + Offset(8.0 * i, 3.0 * i));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await _wait(t, 1200);
    await t.tap(find.byKey(const Key('recording-stop')));
    await _wait(t, 1500);
    expect(recordings.isRecording, isFalse);
    final card = doc().nodes.lastWhere((n) => n.content is FileContent && n.id != 'talk');
    final kept = VaultPath((card.content as FileContent).path);
    expect(kept.name, startsWith('Recording '));
    expect(await sessionOf(t).vault.readBytes(kept), isNotEmpty);
    final mine = doc().nodes
        .where((n) => n.isInk)
        .expand((n) => n.ink!.strokes)
        .where((s) => s.recorded?.recording == card.id);
    expect(mine, isNotEmpty, reason: 'the stroke keeps when');
    await shot(t, 'recording-kept');
  });

  testWidgets('the recording’s own page plays it, its waveform read from the file', (t) async {
    final demo = await loadTestVault();
    final host = await hostWith({'Ideas.md': '# Ideas'});
    final fs = host.files['a']!;
    await fs.createFolder('Demo/Files');
    await fs.write(_audio, demo[_audio]!);
    final copies = await Directory.systemTemp.createTemp('audio-page');
    await pumpNoteDuo(
      t,
      host,
      alphaOpen(),
      overrides: [
        // The vault is in memory: the page plays a copy on disk, as in an encrypted vault.
        readableFilesProvider.overrideWithValue(
          ReadableFiles(
            root: '/vault',
            encrypted: () => true,
            read: (path) => fs.read(path.value),
            folder: copies.path,
            protection: FakeFileProtection(),
          ),
        ),
      ],
    );
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(FileDestination(VaultPath(_audio)));
    // The player opens, then the file is read: a slow simulator takes longer than a phone.
    for (
      var i = 0;
      i < 300 && t.widgetList<WaveformView>(find.byType(WaveformView)).firstOrNull?.bars == null;
      i++
    ) {
      await _wait(t, 100);
    }
    String text(String key) => t.widget<Text>(find.byKey(Key(key))).data!;
    final bars = t.widget<WaveformView>(find.byType(WaveformView)).bars;
    // ignore: avoid_print
    print('WAVEFORM: ${bars?.map((b) => (b * 9).round()).join()}');
    expect(bars, hasLength(WaveformView.count), reason: 'read from the file');
    expect(bars!.reduce(math.max), 1.0);
    expect(bars.where((b) => b < 0.5), isNotEmpty, reason: 'quiet and loud parts');
    expect(text('audio-details'), '0:09 · m4a · Files');
    await shot(t, 'audio-page');

    await t.tap(find.byKey(const Key('audio-play')));
    await _wait(t, 2000);
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    expect(text('audio-elapsed'), isNot('0:00'));
    await shot(t, 'audio-page-playing');
    await _wait(t, 8000);
    expect(find.bySemanticsLabel('Play'), findsOneWidget, reason: 'played to its end');
    expect(text('audio-elapsed'), '0:00', reason: 'back at the start');

    // Leaving the page lets the copy go.
    tabsOf(t).open(NoteDestination(VaultPath('Ideas.md')));
    await _wait(t, 1000);
    expect(copies.listSync(), isEmpty);
    copies.deleteSync(recursive: true);
  });
}
