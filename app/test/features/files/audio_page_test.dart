// An audio file's page on a fake vault, player and waveform: its name and details, play and
// pause, 15 s back and on with the times, a tap on the waveform, a file that can't be played,
// the player let go with the page; every control on the screen and big enough to hit.
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/waveform_view.dart';
import 'package:note_duo/features/files/audio_page.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:note_duo/platform/audio_waveform.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../canvas/recording_fakes.dart';
import '../../layout_rules.dart';
import '../../shell/support.dart';

final class _FakeWaveform implements AudioWaveformPort {
  final asked = <(String, int, Duration?)>[];

  @override
  Future<AudioShape?> read(String file, {required int count, Duration? length}) async {
    asked.add((file, count, length));
    return (bars: [for (var i = 0; i < count; i++) (i % 4) / 3], length: length ?? Duration.zero);
  }
}

void main() {
  late FakePlayer player;
  late _FakeWaveform waveform;
  const recording = 'Attachments/Recording 20261126090000.m4a';

  setUp(() {
    player = FakePlayer()..length = const Duration(seconds: 42);
    waveform = _FakeWaveform();
  });

  Future<void> openAudio(WidgetTester tester, String path) async {
    final host = await hostWith({'Ideas.md': '# Ideas'});
    final fs = host.files['a']!;
    await fs.createFolder('Attachments');
    await fs.write(recording, Uint8List(8));
    await fs.write('Song.ogg', Uint8List(8));
    await pumpNoteDuo(
      tester,
      host,
      alphaOpen(),
      overrides: [
        audioPortsProvider.overrideWithValue((recorder: FakeRecorder.new, player: () => player)),
        audioWaveformProvider.overrideWithValue(waveform),
        fileViewsProvider.overrideWithValue(const FileViews(canOpen: false, canShare: true)),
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
    tabsOf(tester).open(FileDestination(VaultPath(path)));
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('a recording opens in the player: its name, length, type and folder, its waveform', (
    tester,
  ) async {
    await openAudio(tester, recording);
    expect(player.opened, '/vault/$recording');
    expect(textOf(tester, 'audio-name'), 'Recording 20261126090000');
    expect(textOf(tester, 'audio-details'), '0:42 · m4a · Attachments');
    expect(waveform.asked, [('/vault/$recording', WaveformView.count, const Duration(seconds: 42))]);
    expect(tester.widget<WaveformView>(find.byType(WaveformView)).bars, hasLength(WaveformView.count));
    expect(textOf(tester, 'audio-elapsed'), '0:00');
    expect(textOf(tester, 'audio-remaining'), '−0:42');
    for (final key in ['audio-back', 'audio-play', 'audio-forward', 'audio-scrubber', 'audio-waveform']) {
      expectOnScreen(tester, find.byKey(Key(key)), reason: key);
    }
    for (final key in ['audio-back', 'audio-play', 'audio-forward']) {
      expectHittable(tester, find.byKey(Key(key)));
    }
    await closeApp(tester);
  });

  testWidgets('play and pause; 15 s on and back move the times; a tap on the waveform seeks', (tester) async {
    await openAudio(tester, recording);
    await tap(tester, 'audio-play');
    expect(player.playing, isTrue);
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    await tap(tester, 'audio-play');
    expect(player.playing, isFalse);

    // Whole seconds: it played for a few milliseconds of the real clock.
    await tap(tester, 'audio-forward');
    expect(player.sought.last.inSeconds, 15);
    expect(textOf(tester, 'audio-elapsed'), '0:15');
    expect(textOf(tester, 'audio-remaining'), '−0:27');
    await tap(tester, 'audio-back');
    expect(player.sought.last.inSeconds, 0);

    final wave = tester.getRect(find.byKey(const Key('audio-waveform')));
    await tester.tapAt(Offset(wave.left + wave.width / 2, wave.center.dy));
    await tester.pump(const Duration(milliseconds: 300));
    expect(player.sought.last, const Duration(seconds: 21));
    expect(textOf(tester, 'audio-elapsed'), '0:21');
    await closeApp(tester);
  });

  testWidgets('a file the player can’t open has Share; leaving the page lets the player go', (tester) async {
    player.failOpen = Exception('unsupported');
    await openAudio(tester, 'Song.ogg');
    expect(find.byKey(const Key('audio-cant-play')), findsOneWidget);
    expect(find.byKey(const Key('file-other-share')), findsOneWidget);
    await closeApp(tester);

    player = FakePlayer();
    await openAudio(tester, recording);
    expect(player.disposed, isFalse);
    tabsOf(tester).open(NoteDestination(VaultPath('Ideas.md')));
    await tester.pumpAndSettle();
    expect(find.byType(AudioPage), findsNothing);
    expect(player.disposed, isTrue);
    await closeApp(tester);
  });
}
