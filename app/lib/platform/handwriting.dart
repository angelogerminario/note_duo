import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Reading handwriting (internal 554–555): Apple's Vision on the iPhone, the iPad and the Mac
// (ios/Runner/Handwriting.swift, macos/Runner/Handwriting.swift). Other systems have none yet; the
// text read is kept in the file, so they still search it.

/// A pen stroke to read: x, y, pressure per point (canvas points), and its width.
typedef HandwritingStroke = ({Float64List points, double width});

abstract interface class HandwritingReader {
  /// Whether this device reads handwriting.
  bool get available;

  /// The lines written in [strokes], top to bottom, joined by `\n` ("" when nothing reads as
  /// text); null when this device can't read handwriting or reading failed.
  Future<String?> read(List<HandwritingStroke> strokes);
}

final handwritingReaderProvider = Provider<HandwritingReader>(
  (ref) => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS => const VisionHandwriting(),
    _ => const NoHandwriting(),
  },
);

final class VisionHandwriting implements HandwritingReader {
  const VisionHandwriting();

  static const _channel = MethodChannel('noteduo/handwriting');

  @override
  bool get available => true;

  @override
  Future<String?> read(List<HandwritingStroke> strokes) async {
    if (strokes.isEmpty) return '';
    try {
      return await _channel.invokeMethod<String>('read', {
        'strokes': [for (final s in strokes) s.points],
        'widths': [for (final s in strokes) s.width],
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final class NoHandwriting implements HandwritingReader {
  const NoHandwriting();

  @override
  bool get available => false;

  @override
  Future<String?> read(List<HandwritingStroke> strokes) async => null;
}
