// A recording's card (CANVAS.md §4): its sound's shape and length before it is played, filling
// as it plays; a sound that can't be read is a flat line and still plays; the strip's name.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/cards/card_strip.dart';
import 'package:note_duo/canvas/recording/recording_files.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:note_duo/platform/audio_waveform.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'recording_fakes.dart';

const _file = 'Attachments/Recording 20261126090000.m4a';

final class _Waveform implements AudioWaveformPort {
  _Waveform(this.shape);

  final AudioShape? shape;
  final asked = <String>[];

  @override
  Future<AudioShape?> read(String file, {required int count, Duration? length}) async {
    asked.add(file);
    return shape;
  }
}

Future<FakePlayer> _open(WidgetTester tester, _Waveform waveform) async {
  final player = FakePlayer()..length = const Duration(seconds: 12);
  final board = jsonEncode({
    'nodes': [
      {'id': 'r', 'type': 'file', 'file': _file, 'x': 0, 'y': 0, 'width': 320, 'height': 120},
    ],
  });
  await pumpNoteDuo(
    tester,
    await hostWith({'B.canvas': board}),
    alphaOpen(),
    overrides: [
      audioPortsProvider.overrideWithValue((recorder: FakeRecorder.new, player: () => player)),
      recordingFilesProvider.overrideWithValue(FakeRecordingFiles()),
      audioWaveformProvider.overrideWithValue(waveform),
      readableFilesProvider.overrideWithValue(
        ReadableFiles(
          root: '/vault',
          encrypted: () => false,
          read: (_) async => Uint8List(0),
          folder: '/nowhere',
          protection: FakeFileProtection(),
        ),
      ),
    ],
  );
  tabsOf(tester).open(CanvasDestination(VaultPath('B.canvas')));
  await tester.pumpAndSettle();
  return player;
}

WaveformView _view(WidgetTester tester) => tester.widget<WaveformView>(find.byType(WaveformView));
String _time(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('audio-time-r'))).data!;

void main() {
  testWidgets('its shape and length before it plays; the shape fills as it plays', (tester) async {
    final waveform = _Waveform((bars: List.filled(44, 0.5), length: const Duration(seconds: 12)));
    final player = await _open(tester, waveform);
    expect(waveform.asked, ['/vault/$_file']);
    expect(_view(tester).bars, hasLength(44));
    expect(_view(tester).progress, 0);
    expect(_time(tester), '0:12');

    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('audio-play-r'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    player.report(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_view(tester).progress, closeTo(0.5, 0.1));
    expect(_time(tester), '0:06');
    await tester.tap(find.byKey(const Key('player-close')));
    await tester.pump(const Duration(milliseconds: 400));
    expect((_view(tester).progress, _time(tester)), (0.0, '0:12'));
    expect(waveform.asked, hasLength(1), reason: 'read once');
    await closeApp(tester);
  });

  testWidgets('a sound that can’t be read: a flat line, and it still plays', (tester) async {
    final player = await _open(tester, _Waveform(null));
    expect(_view(tester).bars, isNull);
    expect(find.byKey(const ValueKey('audio-time-r')), findsNothing, reason: 'its length isn’t known');
    expect(tester.takeException(), isNull);
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('audio-play-r'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(player.playing, isTrue);
    await tester.tap(find.byKey(const Key('player-close')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.state<CanvasBoardState>(find.byType(CanvasBoard)).board.selection.isEmpty, isTrue);
    await closeApp(tester);
  });

  test('a recording is named by when it started, another sound by its file', () {
    String? name(String path) => stripTitleOf(
      CanvasNode(id: 'x', content: FileContent(path), frame: const CanvasRect(0, 0, 200, 100)),
    )?.title;
    expect(name('A/Recording 20011126090507.m4a'), '26 Nov 2001, 09:05');
    expect(name('Recording ${DateTime.now().year}0301180000.m4a'), '1 Mar, 18:00');
    expect(name('Recording 20261399000000.m4a'), 'Recording 20261399000000.m4a');
    expect(name('Song.mp3'), 'Song.mp3');
  });
}
