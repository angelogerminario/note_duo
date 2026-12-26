import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import 'picture_bytes.dart';

/// The sheet under a picture one can see through.
const whiteSheet = Color(0xFFFFFFFF), darkSheet = Color(0xFF1C1C1E);

/// What a picture is drawn on, so it shows in light and in dark mode: an SVG on white (most expect
/// a light page), one with see-through parts on [sheetFor]'s; null: it covers its own ground.
final pictureGroundProvider = FutureProvider.autoDispose.family<Color?, VaultPath>((ref, path) async {
  if (path.kind == VaultItemKind.drawing) return whiteSheet;
  final bytes = await ref.watch(pictureBytesProvider(path).future);
  if (bytes.isEmpty) return null;
  // Small: a look at it is enough.
  final codec = await CappedImage.codec(bytes, width: 32);
  try {
    final image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    return pixels == null ? null : sheetFor(pixels.buffer.asUint8List());
  } finally {
    codec.dispose();
  }
}, retry: (_, _) => null);

/// The sheet for a picture of these [rgba] pixels: none when it has no see-through part, dark under
/// one drawn in nearly white, else white.
Color? sheetFor(Uint8List rgba) {
  var clear = 0, light = 0.0, ink = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final alpha = rgba[i + 3];
    if (alpha < 128) clear++;
    light += alpha * (0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2]) / 255;
    ink += alpha;
  }
  if (clear * 100 < rgba.length ~/ 4) return null;
  return ink > 0 && light / ink > 0.85 ? darkSheet : whiteSheet;
}
