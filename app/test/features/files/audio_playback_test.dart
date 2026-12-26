// The audio page's player on a fake one: where it is between the player's reports, play and
// pause, seeks kept within the file, 15 s back and on, the start again at the end.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/files/audio_playback.dart';

import '../../canvas/recording_fakes.dart';

void main() {
  late FakePlayer player;
  late DateTime now;
  late AudioPlayback playback;

  setUp(() {
    player = FakePlayer()..length = const Duration(seconds: 40);
    now = DateTime(2026, 12, 12, 9);
    playback = AudioPlayback(player, now: () => now);
  });

  test('opens the file: its length, at the start, paused', () async {
    expect(await playback.open('/vault/a.m4a'), isTrue);
    expect(player.opened, '/vault/a.m4a');
    expect(playback.isReady, isTrue);
    expect(playback.length, const Duration(seconds: 40));
    expect(playback.position, Duration.zero);
    expect(playback.isPlaying, isFalse);
  });

  test('a file the player can’t open isn’t ready, and nothing plays', () async {
    final broken = AudioPlayback(FakePlayer()..failOpen = Exception('unsupported'), now: () => now);
    expect(await broken.open('/vault/a.ogg'), isFalse);
    await broken.play();
    expect(broken.isReady, isFalse);
    expect(broken.isPlaying, isFalse);
  });

  test('playing, the place runs on between reports and stops where it is paused', () async {
    await playback.open('/vault/a.m4a');
    await playback.toggle();
    expect(player.playing, isTrue);
    now = now.add(const Duration(milliseconds: 700));
    expect(playback.position, const Duration(milliseconds: 700));
    player.report(const Duration(seconds: 2)); // the player's own word wins
    now = now.add(const Duration(milliseconds: 100));
    expect(playback.position, const Duration(milliseconds: 2100));
    await playback.toggle();
    expect(player.playing, isFalse);
    now = now.add(const Duration(seconds: 5));
    expect(playback.position, const Duration(milliseconds: 2100));
  });

  test('a seek stays within the file; 15 s back and on move from where it is', () async {
    await playback.open('/vault/a.m4a');
    await playback.seek(const Duration(seconds: 10));
    await playback.skip(AudioPlayback.skipBy);
    expect(playback.position, const Duration(seconds: 25));
    await playback.skip(AudioPlayback.skipBy);
    expect(playback.position, const Duration(seconds: 40));
    await playback.seek(const Duration(seconds: 5));
    await playback.skip(-AudioPlayback.skipBy);
    expect(playback.position, Duration.zero);
    expect(player.sought, const [
      Duration(seconds: 10),
      Duration(seconds: 25),
      Duration(seconds: 40),
      Duration(seconds: 5),
      Duration.zero,
    ]);
  });

  test('at the end it goes back to the start, paused, and plays from there', () async {
    await playback.open('/vault/a.m4a');
    await playback.play();
    player.report(const Duration(seconds: 39));
    player.complete();
    expect(playback.isPlaying, isFalse);
    expect(playback.position, Duration.zero);
    expect(player.sought.last, Duration.zero);
  });

  test('a paused player’s reports don’t move it; disposing it lets the player go', () async {
    await playback.open('/vault/a.m4a');
    await playback.seek(const Duration(seconds: 12));
    player.report(Duration.zero);
    expect(playback.position, const Duration(seconds: 12));
    playback.dispose();
    expect(player.disposed, isTrue);
  });
}
