import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/licenses.dart';
import 'package:note_duo/features/settings/licenses_page.dart';
import 'package:note_duo/services/build_packages.g.dart' as listed;
import 'package:note_duo/services/license_texts.dart';

import '../../tool/build_packages.dart';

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

  test('packages that only build and test the app are listed, none that is in it', () {
    final graph = File('../.dart_tool/package_graph.json').readAsStringSync();
    final now = buildPackages(graph);
    expect(now, containsAll(['test', 'analyzer', 'coverage', 'flutter_test', 'hooks']));
    for (final inside in ['flutter', 'forui', 'riverpod', 'sqlite3', 'pdfium_dart', 'xterm']) {
      expect(now, isNot(contains(inside)));
    }
    expect(now.difference(listed.buildPackages), isEmpty, reason: 'run dart run tool/build_packages.dart');
    final all = {for (final line in RegExp('"name": *"([^"]+)"').allMatches(graph)) line[1]!};
    expect(
      listed.buildPackages.intersection(all).difference(now),
      isEmpty,
      reason: 'in the app now: run it again',
    );
  });

  test('a text shared with a build tool names only who is in the app', () async {
    const text = 'Do what you want.';
    const shared = LicenseEntryWithLineBreaks(['analyzer', 'forui'], text);
    const tool = LicenseEntryWithLineBreaks(['analyzer', 'test'], text);
    expect(LicenseGroup.of(shared), LicenseGroup.packages);
    expect(LicenseGroup.of(tool), isNull);
    expect((await licenseTexts([shared])).single.owners.keys, ['forui']);
  });
}
