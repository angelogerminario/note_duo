import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_waveform/just_waveform.dart';
import 'package:path_provider/path_provider.dart';

// An audio file's loudness over time, for the audio page's and a recording card's waveform
// (internal 1215): `just_waveform` reads it with the system's decoder on a thread of its own
// (ExtAudioFile on iOS and macOS, MediaCodec on Android: AAC in an M4A, MP3, WAV…). Windows and
// Linux have none: a flat line is drawn.

/// How a file sounds: its loudness in `bars` from its start to its end (0–1 of the loudest) and
/// how long it is.
typedef AudioShape = ({List<double> bars, Duration length});

/// Reads how loud an audio file is along its length.
abstract interface class AudioWaveformPort {
  /// [file]'s shape in [count] bars; null when this device can't read it. [length] when it is
  /// known sets how finely it is read.
  Future<AudioShape?> read(String file, {required int count, Duration? length});
}

final audioWaveformProvider = Provider<AudioWaveformPort>((ref) => const PackageWaveform());

final class PackageWaveform implements AudioWaveformPort {
  const PackageWaveform();

  static var _readings = 0;

  @override
  Future<AudioShape?> read(String file, {required int count, Duration? length}) async {
    if (!(Platform.isIOS || Platform.isMacOS || Platform.isAndroid) || count <= 0) return null;
    File? out;
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/Waveforms');
      await dir.create(recursive: true);
      // One file per reading: the package tells each reading's progress by its output path.
      out = File('${dir.path}/${file.hashCode.toRadixString(16)}-${_readings++}.wave');
      final done = await JustWaveform.extract(
        audioInFile: File(file),
        waveOutFile: out,
        zoom: WaveformZoom.pixelsPerSecond(length == null ? 25 : pixelsPerSecond(count, length)),
      ).firstWhere((progress) => progress.waveform != null).timeout(const Duration(seconds: 30));
      final wave = done.waveform!;
      return (bars: waveformBars(waveformPixels(wave.data, wave.flags), count), length: wave.duration);
    } on Object catch (error) {
      // A file the system can't decode, or a reading that never ends: no waveform.
      debugPrint('No waveform: ${error.runtimeType}');
      return null;
    } finally {
      if (out != null && out.existsSync()) out.deleteSync();
    }
  }
}

/// A waveform's pixels without its file's header: with 16-bit samples ([flags] 0)
/// `just_waveform` 0.0.7 starts its [data] five values early, inside the header, whose numbers
/// (the samples a pixel stands for, the length) would show as a loud first bar.
List<int> waveformPixels(List<int> data, int flags) =>
    flags == 0 && data.length >= 5 ? data.sublist(5) : data;

/// How finely to read a file [length] long for [count] bars: about four readings a bar, at
/// most 100 a second (a long recording stays small).
int pixelsPerSecond(int count, Duration length) {
  final seconds = length.inMilliseconds / 1000;
  if (seconds <= 0) return 100;
  return (count * 4 / seconds).ceil().clamp(1, 100);
}

/// [count] bars from a waveform's [minMax] (a pixel's lowest then highest sample, pixel after
/// pixel): each the loudest pixel of its stretch, over the loudest of all (0–1). A file with
/// fewer pixels than bars repeats them; a silent one is all zeros.
List<double> waveformBars(List<int> minMax, int count) {
  if (count <= 0) return const [];
  final pixels = minMax.length ~/ 2;
  final bars = List<double>.filled(count, 0);
  if (pixels == 0) return bars;
  for (var b = 0; b < count; b++) {
    final from = b * pixels ~/ count, to = math.max(from + 1, (b + 1) * pixels ~/ count);
    var peak = 0;
    for (var p = from; p < to; p++) {
      peak = math.max(peak, math.max(minMax[2 * p].abs(), minMax[2 * p + 1].abs()));
    }
    bars[b] = peak.toDouble();
  }
  final loudest = bars.reduce(math.max);
  return loudest == 0 ? bars : [for (final bar in bars) bar / loudest];
}
