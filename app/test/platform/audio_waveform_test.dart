// An audio file's loudness made into the page's bars, how finely it is read, and the type the
// player is told; the package's own reading runs on a device only.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:note_duo/platform/audio_waveform.dart';

void main() {
  test('each bar is the loudest of its stretch, over the loudest of all', () {
    // Four pixels (min, max each), two bars.
    expect(waveformBars([-10, 20, -40, 5, 0, 8, -2, 4], 2), [1.0, 0.2]);
  });

  test('more bars than pixels repeat them; a silent file is all zeros; no pixels, none', () {
    expect(waveformBars([-5, 10, 0, 5], 4), [1.0, 1.0, 0.5, 0.5]);
    expect(waveformBars([0, 0, 0, 0], 3), [0.0, 0.0, 0.0]);
    expect(waveformBars(const [], 3), [0.0, 0.0, 0.0]);
    expect(waveformBars([1, 2], 0), isEmpty);
  });

  test('the package’s header values are not taken for sound', () {
    // Five of the header's 16-bit values, then two pixels.
    const data = [0, 14112, 0, 6250, 0, -10, 20, -5, 10];
    expect(waveformBars(waveformPixels(data, 0), 2), [1.0, 0.5]);
    expect(waveformPixels([-1, 2], 1), [-1, 2], reason: '8-bit data starts where it should');
  });

  test('a file is read about four times a bar, at most 100 times a second', () {
    expect(pixelsPerSecond(100, const Duration(seconds: 40)), 10);
    expect(pixelsPerSecond(100, const Duration(seconds: 1)), 100);
    expect(pixelsPerSecond(100, const Duration(hours: 2)), 1);
    expect(pixelsPerSecond(100, Duration.zero), 100);
  });

  test('the player is told the type by the extension, or nothing', () {
    expect(audioMimeType('/a/Recording 1.m4a'), 'audio/mp4');
    expect(audioMimeType('/a/Song.MP3'), 'audio/mpeg');
    expect(audioMimeType('/a/take.wav'), 'audio/wav');
    expect(audioMimeType('/a/odd.xyz'), isNull);
  });
}
