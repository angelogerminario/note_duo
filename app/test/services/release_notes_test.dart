// What's New's list: the asset the app reads says what `docs/releases/` says, the newest first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/release_text.dart';

void main() {
  test('the asset is docs/releases/, or `dart run tool/release_notes.dart` (in app/) wasn’t run', () {
    final asset = File('assets/release_notes.json').readAsStringSync(), releases = decodeReleases(asset);
    final written = {
      for (final file in Directory('../docs/releases').listSync().whereType<File>())
        if (file.path.endsWith('.md'))
          file.uri.pathSegments.last.replaceFirst('.md', ''): releaseLines(file.readAsStringSync()),
    };
    expect({for (final r in releases) r.version: r.lines}, written);
    expect(releases.every((r) => r.date != null && r.lines.isNotEmpty), isTrue);
    expect(encodeReleases(releases), asset, reason: 'in order, and as the tool writes it');
  });

  test('the notes are short, plain sentences', () {
    for (final release in decodeReleases(File('assets/release_notes.json').readAsStringSync())) {
      for (final line in release.lines) {
        expect(line, isNot(matches('[:;—–]')), reason: 'nothing joined by a colon, a semicolon or a dash');
        for (final sentence in line.split('. ')) {
          expect(sentence.length, lessThanOrEqualTo(100), reason: line);
        }
      }
    }
  });

  test('versions go by their numbers', () {
    final versions = ['0.1.10', '1.0', '0.1.9', '0.2.0', '0.1.0']..sort(compareVersions);
    expect(versions, ['0.1.0', '0.1.9', '0.1.10', '0.2.0', '1.0']);
    expect(compareVersions('1.0', '1.0.0'), 0);
  });
}
