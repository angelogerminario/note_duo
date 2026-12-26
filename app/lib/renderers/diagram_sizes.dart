import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/device_preferences.dart';
import '../services/short_key.dart';

/// How big each diagram was when it was drawn last, by its source's key ([DiagramSizes.key]), the
/// oldest first: `{"3f2a91c4-84": [320, 210.5]}`.
const diagramSizesPreference = Preference<Map<String, Object?>?>('diagrams.sizes', Saved.map);

/// The sizes diagrams were drawn at, kept on this device: the page holds a diagram's place until
/// its picture is there, and nothing moves as it comes. The keys tell nothing of the notes.
final diagramSizesProvider = Provider<DiagramSizes>((ref) {
  ref.watch(devicePreferencesProvider.select((p) => p.hasValue)); // read: the places are measured again
  return DiagramSizes(ref);
});

final class DiagramSizes {
  DiagramSizes(this._ref);

  final Ref _ref;

  /// How many are kept, on the device and of the mistakes.
  static const most = 300;

  /// The room held for a diagram never drawn here.
  static const unknown = 160.0;

  /// What this launch drew, before (or without) the device's file; the mistakes it met.
  final _drawn = <String, Size>{};
  final _mistakes = <String, String>{};

  static String key(String source) => shortKey(source.trim());

  /// The size [source]'s picture had last; null: never drawn here.
  Size? of(String source) {
    final k = key(source);
    if (_drawn[k] case final size?) return size;
    return switch (_ref.read(devicePreferencesProvider).value?.get(diagramSizesPreference)?[k]) {
      [final num width, final num height] when width > 0 && height > 0 => Size(
        width.toDouble(),
        height.toDouble(),
      ),
      _ => null,
    };
  }

  /// How high [source]'s picture is in a column [width] wide: a wide one shrinks to fit.
  double heightIn(String source, double width) => switch (of(source)) {
    final size? => size.width <= width ? size.height : size.height * width / size.width,
    null => unknown,
  };

  /// [source] was drawn [size] big: kept when that is news.
  void drawn(String source, Size size) {
    final k = key(source), last = of(source);
    _mistakes.remove(k);
    if (last != null && (last.width - size.width).abs() < 1 && (last.height - size.height).abs() < 1) return;
    _keep(_drawn, k, size);
    final saved = _ref.read(devicePreferencesProvider.notifier).change((p) {
      final sizes = {...?p.get(diagramSizesPreference)}..remove(k);
      _keep(sizes, k, [_short(size.width), _short(size.height)]);
      return p.withValue(diagramSizesPreference, sizes);
    });
    // Only a convenience: without it the next launch holds [unknown]'s room.
    unawaited(saved.catchError((Object _) {}));
  }

  /// Why [source] couldn't be drawn, this launch; null: it could, or it wasn't tried.
  String? mistake(String source) => _mistakes[key(source)];

  void failed(String source, String message) => _keep(_mistakes, key(source), message);

  static double _short(double length) => (length * 10).roundToDouble() / 10;

  static void _keep<T>(Map<String, T> map, String key, T value) {
    map[key] = value;
    while (map.length > most) {
      map.remove(map.keys.first);
    }
  }
}
