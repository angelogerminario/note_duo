// What a picture lies on: a sheet under one with see-through parts, so it shows in both modes.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/files/picture_ground.dart';

Uint8List _pixels(List<(int, int, int, int)> of) => Uint8List.fromList([
  for (final (r, g, b, a) in of) ...[r, g, b, a],
]);

void main() {
  const clear = (0, 0, 0, 0), black = (0, 0, 0, 255), white = (255, 255, 255, 255), red = (220, 40, 40, 255);

  test('a photo has none; a logo a white one, a white logo a dark one', () {
    expect(sheetFor(_pixels([black, white, red, black])), isNull);
    expect(sheetFor(_pixels([clear, black, black, clear])), whiteSheet);
    expect(sheetFor(_pixels([clear, red, white, clear])), whiteSheet);
    expect(sheetFor(_pixels([clear, white, white, clear])), darkSheet);
    expect(sheetFor(_pixels([clear, clear])), whiteSheet, reason: 'nothing on it');
  });
}
