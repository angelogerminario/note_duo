// A picture's EXIF data: read from the file's bytes, and how its values read. The picture is the test
// vault's, with made-up data.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/files/exif_words.dart';
import 'package:note_duo/features/files/picture_exif.dart';

void main() {
  final photo = File('assets/test_vault/Demo/Files/Mountains.jpg').readAsBytesSync();
  Map<String, String> asMap(List<ExifRow> rows) => {for (final r in rows) r.name: r.value};

  test('a photo: taken, camera, place, and all of it in groups', () async {
    final exif = await readPictureExif(photo);
    expect(exif.taken, '12 Jun 2026, 18:42');
    expect(asMap(exif.camera), {
      'Camera': 'iPhone 17 Pro',
      'Lens': 'Back triple camera, 24\u00A0mm',
      'Exposure': '1/250 s',
      'Aperture': 'f/1.78',
      'ISO': '64',
    });
    expect(placeText(exif.place!), '38.7223, −9.1393');
    final groups = {for (final g in exif.groups) g.title: asMap(g.rows)};
    expect(groups.keys, ['Date', 'Camera', 'Exposure', 'Location', 'Picture', 'Other']);
    expect(groups['Date'], {
      'Taken': '12 Jun 2026, 18:42:07',
      'Time zone': '+01:00',
      'Edited': '12 Jun 2026, 20:05:31',
    });
    expect(groups['Exposure'], {
      'Time': '1/250 s',
      'Aperture': 'f/1.78',
      'ISO': '64',
      'Bias': '0 EV',
      'Program': 'Automatic',
      'Metering': 'Whole picture',
      'White balance': 'Automatic',
      'Flash': 'Off',
    });
    expect(groups['Location'], {
      'Latitude': '38.7223° N',
      'Longitude': '9.1393° W',
      'Altitude': '112 m',
      'Direction': '284°',
    });
    expect(groups['Picture'], {'Orientation': 'Upright', 'Color space': 'sRGB', 'Resolution': '72 dpi'});
    expect(groups['Other']!.keys, contains('Scene capture type'));
    expect(groups['Other']!.keys.where((name) => name.contains('Offset')), isEmpty);
    expect(groups['Other']!.values, everyElement(isNotEmpty));
  });

  test('nothing for a picture without, a broken one and an empty one; part of a file cut off', () async {
    for (final bytes in [
      File('assets/test_vault/Demo/Files/Lighthouse.jpg').readAsBytesSync(),
      Uint8List.fromList('not a picture'.codeUnits),
      Uint8List(0),
    ]) {
      expect((await readPictureExif(bytes)).isEmpty, isTrue);
    }
    // Cut off in the middle of its data: what can be read, without an error.
    for (var end = 20; end < 900; end += 40) {
      expect((await readPictureExif(Uint8List.sublistView(photo, 0, end))).place, anyOf(isNull, isNotNull));
    }
  });

  test('the values’ words', () {
    expect([1 / 250, 1 / 3, 0.6, 1.0, 30.0, 0.0].map(exposureText), [
      '1/250 s',
      '1/3 s',
      '0.6 s',
      '1 s',
      '30 s',
      null,
    ]);
    expect([0.0, 1 / 3, -1.0].map(biasText), ['0 EV', '+0.33 EV', '−1 EV']);
    expect([null, 0, 1, 16, 25].map(flashText), [null, 'Off', 'On', 'Off', 'On']);
    expect([shortNumber(100), shortNumber(1.8), shortNumber(1.78)], ['100', '1.8', '1.78']);
    expect(cameraName('NIKON CORPORATION', 'NIKON Z 6'), 'NIKON Z 6');
    expect(cameraName('SONY', 'ILCE-7M3'), 'SONY ILCE-7M3');
    expect(altitudeText(12.3, below: true), '−12 m');
    expect(tagName('EXIF SceneCaptureType'), 'Scene capture type');
    expect(tagName('GPS GPSDate'), 'GPS date');
    expect(shortLens('EF50mm f/1.8 STM', 'Canon EOS R6'), 'EF50mm f/1.8 STM');
  });
}
