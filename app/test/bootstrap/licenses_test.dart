import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every notice is in the app and has a text', () async {
    final entries = await readBundledLicenses(rootBundle).toList();
    expect(entries.map((e) => e.packages.single), bundledLicenses.keys);
    for (final entry in entries) {
      expect(entry.paragraphs.length, greaterThan(2), reason: entry.packages.single);
    }
  });

  test("the app's own license is the repository's", () {
    final own = File('assets/licenses/note_duo.txt').readAsStringSync();
    expect(own, endsWith(File('../LICENSE').readAsStringSync()));
  });

  test('every bundled font and every file in licenses is listed', () {
    final needed = [
      for (final folder in Directory('assets/fonts').listSync().whereType<Directory>())
        'fonts/${folder.uri.pathSegments.lastWhere((s) => s.isNotEmpty)}/OFL.txt',
      for (final file in Directory('assets/licenses').listSync().whereType<File>())
        'licenses/${file.uri.pathSegments.last}',
    ];
    expect(needed, isNotEmpty);
    expect(needed.toSet().difference(bundledLicenses.values.toSet()), isEmpty);
  });
}
