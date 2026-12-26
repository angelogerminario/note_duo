// A video's page on a fake vault and player: its picture and the recording's controls under it, a
// tap on the picture and Space, the player let go with the page; a card when it can't be played.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/platform/video.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../canvas/recording_fakes.dart';
import '../../layout_rules.dart';
import '../../shell/support.dart';

final class _FakeVideo extends FakePlayer implements VideoPlayerPort {
  @override
  Size size = const Size(1920, 1080);

  @override
  Widget view() => const ColoredBox(key: Key('fake-video'), color: Color(0xFF000000));
}

void main() {
  late _FakeVideo player;

  setUp(() => player = _FakeVideo()..length = const Duration(seconds: 42));

  Future<void> openVideo(WidgetTester tester, {Size size = const Size(402, 874)}) async {
    final host = await hostWith({'Ideas.md': '# Ideas'});
    await host.files['a']!.write('Harbour.mov', Uint8List(8));
    await pumpNoteDuo(
      tester,
      host,
      alphaOpen(),
      size: size,
      overrides: [
        fileViewsProvider.overrideWithValue(const FileViews(canOpen: false, canShare: true)),
        videoPlayerProvider.overrideWithValue(() => player),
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
    tabsOf(tester).open(FileDestination(VaultPath('Harbour.mov')));
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

  for (final (name, video, size) in [
    ('a phone', const Size(1920, 1080), const Size(402, 874)),
    ('a phone, a tall video', const Size(1080, 1920), const Size(402, 874)),
    ('a wide window', const Size(1920, 1080), const Size(1200, 800)),
  ]) {
    testWidgets('$name: the picture keeps its shape, over the controls', (tester) async {
      player.size = video;
      await openVideo(tester, size: size);
      expect(player.opened, '/vault/Harbour.mov');
      final picture = find.byKey(const Key('fake-video'));
      expectOnScreen(tester, picture);
      expect(tester.getSize(picture).aspectRatio, moreOrLessEquals(video.aspectRatio, epsilon: 0.01));
      for (final key in ['audio-back', 'audio-play', 'audio-forward']) {
        expectOnScreen(tester, find.byKey(Key(key)));
        expectHittable(tester, find.byKey(Key(key)));
      }
      expect(
        tester.getRect(picture).bottom,
        lessThanOrEqualTo(tester.getRect(find.byKey(const Key('audio-scrubber'))).top),
      );
      expect(textOf(tester, 'audio-remaining'), '−0:42');
      await closeApp(tester);
    });
  }

  testWidgets('play, a tap on the picture and Space; 15 s on; the page gone, the player too', (tester) async {
    await openVideo(tester);
    await tester.tap(find.byKey(const Key('audio-play')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(player.playing, isTrue);
    await tester.tap(find.byKey(const Key('video-picture')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(player.playing, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(player.playing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(player.playing, isFalse);
    await tester.tap(find.byKey(const Key('audio-forward')));
    await tester.pumpAndSettle();
    expect(player.sought.last.inSeconds, 15);
    expect(textOf(tester, 'audio-elapsed'), '0:15');

    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(player.disposed, isTrue);
    await closeApp(tester);
  });

  testWidgets('a video this system can’t play gets its card', (tester) async {
    player.failOpen = Exception('no decoder');
    await openVideo(tester);
    expect(find.byKey(const Key('video-cant-play')), findsOneWidget);
    expect(find.byKey(const Key('file-other-share')), findsOneWidget);
    expect(find.byKey(const Key('file-other-share')), findsOneWidget);
    await closeApp(tester);
  });
}
