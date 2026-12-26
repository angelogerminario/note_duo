// Recordings on a canvas (CANVAS.md §4 "Recordings"), on a vault in memory with fake audio: what is
// written while recording keeps when; stopping keeps the audio and adds its card above the writing, one
// undo step; no microphone, no recording; playing brings the recording's writing from faint to full as
// it is reached; seeking, the end, closing; a tap's time.
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/document/canvas_document.dart';
import 'package:note_duo/canvas/recording/canvas_recordings.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:vault/vault.dart';

import 'canvas_document_test.dart' show open;
import 'recording_fakes.dart';

InkStroke _line(double x, double y, RecordedAt? at) => InkStroke(
  points: InkStroke.parsePoints('${(x * 10).round()} ${(y * 10).round()} 128 800 0 0')!,
  recorded: at,
);

String _draw(CanvasDocument document, double x, double y, [RecordedAt? at]) {
  late String id;
  document.apply((doc) {
    final added = doc.addStroke(_line(x, y, at ?? document.recordingNow))!;
    id = added.id;
    return added.doc;
  });
  return id;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var now = DateTime(2026, 11, 26, 8, 15);
  late FakeRecorder recorder;
  late FakePlayer player;
  late FakeRecordingFiles files;

  CanvasRecordings recordingsOf(CanvasDocument document) {
    final r = CanvasRecordings(
      document: document,
      ports: (recorder: () => recorder, player: () => player),
      files: files,
      now: () => now,
    );
    addTearDown(r.dispose);
    return r;
  }

  setUp(() {
    now = DateTime(2026, 11, 26, 8, 15);
    recorder = FakeRecorder();
    player = FakePlayer();
    files = FakeRecordingFiles();
  });

  test(
    'records: writing keeps when; stop keeps the audio and adds its card above it, one undo step',
    () async {
      final document = await open();
      final r = recordingsOf(document);
      expect(await r.start(center: const CanvasPoint(0, 0)), isTrue);
      expect(r.isRecording, isTrue);
      expect(recorder.path, startsWith('/scratch/recording-'));
      now = now.add(const Duration(milliseconds: 1250));
      final drawing = _draw(document, 100, 500);
      now = now.add(const Duration(seconds: 2));
      _draw(document, 100, 520);
      final strokes = document.doc!.node(drawing)!.ink!.strokes;
      final id = strokes.first.recorded!.recording;
      expect(strokes.map((s) => s.recorded!.ms), [1250, 3250]);
      expect(r.elapsed, const Duration(milliseconds: 3250));

      final saved = await r.stop();
      expect(saved, VaultPath('Attachments/Recording 20261126081500.m4a'));
      expect(files.kept.single, (recorder.path, 'Recording 20261126081500.m4a'));
      expect((recorder.stopped, recorder.disposed, r.isRecording), (true, true, false));
      expect(document.recordingNow, isNull);
      final card = document.doc!.node(id)!;
      expect(card.content, const FileContent('Attachments/Recording 20261126081500.m4a'));
      final writing = recordedBounds(document.doc!, id)!;
      expect(card.frame.left, writing.left);
      expect(card.frame.bottom, writing.top - 24);

      _draw(document, 100, 900);
      expect(
        document.doc!.nodes.where((n) => n.isInk).last.ink!.strokes.last.recorded,
        isNull,
        reason: 'stopped',
      );
      document
        ..undo()
        ..undo();
      expect(document.doc!.node(id), isNull, reason: 'the card was one undo step');
      expect(document.doc!.node(drawing)!.ink!.strokes, hasLength(2));
    },
  );

  test('nothing written: the card at the view’s center; no microphone: a problem, nothing kept', () async {
    final document = await open();
    final r = recordingsOf(document);
    await r.start(center: const CanvasPoint(1000, 1000));
    await r.stop();
    final card = document.doc!.nodes.last;
    expect(card.frame.center, const CanvasPoint(1000, 1000));

    recorder = FakeRecorder(allowed: false);
    expect(await r.start(center: const CanvasPoint(0, 0)), isFalse);
    expect((r.isRecording, r.problem), (false, RecordingProblem.microphone));
    recorder
      ..allowed = true
      ..failure = const RecorderMissing();
    expect(await r.start(center: const CanvasPoint(0, 0)), isFalse);
    expect((r.isRecording, r.problem), (false, RecordingProblem.programs));
    r.dismissProblem();
    expect(r.problem, isNull);
    expect(await r.stop(), isNull);
  });

  test(
    'plays: the recording’s writing comes from faint to full as it is reached; seek, end, close',
    () async {
      final document = await open();
      document.apply(
        (doc) => doc.add(
          CanvasNode(
            id: 'r1',
            content: const FileContent('Attachments/Talk.m4a'),
            frame: const CanvasRect(0, -200, 320, 120),
          ),
        ),
      );
      final r = recordingsOf(document);
      const early = RecordedAt('r1', 1000), late = RecordedAt('r1', 3000), other = RecordedAt('r2', 0);

      await r.play('r1');
      expect(
        (player.opened, player.playing, r.isPlaying, r.openRecording),
        ('/play/Attachments/Talk.m4a', true, true, 'r1'),
      );
      expect(r.length, const Duration(seconds: 10));
      expect(r.strength(early), CanvasRecordings.faint);
      expect((r.strength(other), r.strength(null)), (1.0, 1.0));

      now = now.add(const Duration(milliseconds: 1200));
      expect(r.positionMs, 1200);
      expect(r.strength(early), closeTo(0.6, 1e-9));
      expect(r.strength(late), CanvasRecordings.faint);
      player.report(const Duration(milliseconds: 1500));
      expect(r.positionMs, 1500, reason: 'the player’s report wins');

      await r.pause();
      now = now.add(const Duration(seconds: 5));
      expect((r.isPlaying, r.positionMs), (false, 1500));
      await r.seek(3500);
      expect((player.sought.last, r.positionMs), (const Duration(milliseconds: 3500), 3500));
      expect(r.strength(late), 1.0);

      await r.play('r1');
      player.complete();
      player.report(Duration.zero); // a stopped player's report
      expect((r.isPlaying, r.positionMs), (false, 10000));
      expect(r.strength(late), 1.0, reason: 'played to its end: all full');
      await r.play('r1');
      expect((player.sought.last, r.positionMs), (Duration.zero, 0), reason: 'from the start once ended');

      await r.close();
      expect((r.openRecording, player.disposed, r.strength(early)), (null, true, 1.0));
      expect(await r.start(center: const CanvasPoint(0, 0)), isTrue);
      await r.play('r1');
      expect(r.openRecording, isNull, reason: 'nothing plays while recording');
      await r.stop();
    },
  );

  test('a tap’s time: the nearest stroke of the recording, else its text card; names', () {
    final doc =
        CanvasDoc(
              nodes: [
                CanvasNode(
                  id: 't',
                  content: const TextContent('typed'),
                  frame: const CanvasRect(0, 0, 200, 100),
                  recorded: const RecordedAt('r1', 700),
                ),
              ],
            )
            .addStroke(_line(300, 50, const RecordedAt('r1', 2000)))!
            .doc
            .addStroke(_line(300, 58, const RecordedAt('r2', 9)))!
            .doc;
    expect(recordedTimeAt(doc, 'r1', const CanvasPoint(340, 51), tolerance: 6), 2000);
    expect(
      recordedTimeAt(doc, 'r1', const CanvasPoint(340, 55), tolerance: 6),
      2000,
      reason: 'r2’s is nearer but not of r1',
    );
    expect(recordedTimeAt(doc, 'r1', const CanvasPoint(50, 50), tolerance: 6), 700);
    expect(recordedTimeAt(doc, 'r1', const CanvasPoint(340, 300), tolerance: 6), isNull);
    expect(recordedTimeAt(doc, 'r3', const CanvasPoint(340, 51), tolerance: 6), isNull);
    expect(recordedBounds(doc, 'r1')!.left, 0);
    expect(recordedBounds(doc, 'none'), isNull);
    expect(recordingName(DateTime(2026, 1, 2, 3, 4, 5)), 'Recording 20260102030405.m4a');
  });
}
