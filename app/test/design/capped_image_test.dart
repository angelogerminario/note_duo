// Pictures decoded at a size the memory has room for, whatever size their file says.
import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';

/// A PNG that says it is [w] × [h], with only [rows] rows of data in it.
Uint8List _png(int w, int h, {int? rows}) {
  final out = BytesBuilder()..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  List<int> word(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    var crc = 0xFFFFFFFF;
    for (final b in body) {
      crc ^= b;
      for (var k = 0; k < 8; k++) {
        crc = crc.isOdd ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
      }
    }
    out
      ..add(word(data.length))
      ..add(body)
      ..add(word(crc ^ 0xFFFFFFFF));
  }

  chunk('IHDR', [...word(w), ...word(h), 8, 0, 0, 0, 0]);
  chunk('IDAT', zlib.encode(Uint8List((w + 1) * (rows ?? h))));
  chunk('IEND', const []);
  return out.toBytes();
}

void main() {
  test('the size a picture is decoded at', () {
    (int?, int?) size(int w, int h, {int? width, int? height, bool jpeg = false}) {
      final s = CappedImage.sizeFor(w, h, width: width, height: height, jpeg: jpeg);
      return (s.width, s.height);
    }

    expect(size(4000, 3000), (4000, 3000), reason: 'a photo stays whole');
    expect(size(4000, 3000, width: 1000), (1000, 750));
    expect(size(4000, 3000, height: 300), (400, 300));
    expect(size(100, 50, width: 1000), (100, 50), reason: 'never larger');
    expect(size(100000, 1, width: 10), (10, 1));
    final (w, h) = size(16000, 12500, jpeg: true);
    expect(w! * h!, lessThanOrEqualTo(CappedImage.most));
    expect(w / h, closeTo(16 / 12.5, 0.01));
    for (final (w, h) in [(60000, 60000), (1 << 31, 1 << 31), (120000001, 1)]) {
      expect(() => CappedImage.sizeFor(w, h), throwsFormatException, reason: '$w × $h');
    }
  });

  testWidgets('a small picture shows; one that says it is huge is refused, not decoded', (tester) async {
    await tester.runAsync(() async {
      final codec = await CappedImage.codec(_png(64, 32), width: 32);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (32, 16));
      await expectLater(CappedImage.codec(_png(60000, 60000, rows: 1), width: 32), throwsFormatException);
    });
    Future<void> show(Uint8List bytes) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Image(
              key: ObjectKey(bytes),
              image: CappedImage.memory(bytes),
              errorBuilder: (_, _, _) => const Text('refused'),
            ),
          ),
        );
        for (var i = 0; i < 50 && find.text('refused').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
    }

    await show(_png(60000, 60000, rows: 1));
    expect(find.text('refused'), findsOneWidget);
    await show(_png(8, 8));
    expect(find.text('refused'), findsNothing);
  });
}
