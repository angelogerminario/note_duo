// Writes `assets/release_notes.json`, what About › What's New shows, from `docs/releases/<version>.md`:
//   dart run tool/release_notes.dart     (in app/; it is run for every version)
// A version's day is its tag's (`v<version>`), or its notes' last commit's while there is no tag.
import 'dart:io';

import 'package:note_duo/services/release_text.dart';

void main() {
  final app = File.fromUri(Platform.script).parent.parent;
  final notes = Directory('${app.parent.path}/docs/releases');

  DateTime? dayOf(List<String> what) {
    final said = Process.runSync('git', ['log', '-1', '--format=%cs', ...what], workingDirectory: notes.path);
    return said.exitCode == 0 ? DateTime.tryParse('${said.stdout}'.trim()) : null;
  }

  final releases = <Release>[
    for (final file in notes.listSync().whereType<File>())
      if (RegExp(r'^(\d+(?:\.\d+)+)\.md$').firstMatch(file.uri.pathSegments.last)?[1] case final version?)
        (
          version: version,
          date: dayOf(['refs/tags/v$version', '--']) ?? dayOf(['--', file.path]),
          lines: releaseLines(file.readAsStringSync()),
        ),
  ];
  final asset = File('${app.path}/assets/release_notes.json'), text = encodeReleases(releases);
  if (asset.existsSync() && asset.readAsStringSync() == text) {
    stdout.writeln('What’s New is up to date');
    return;
  }
  asset.writeAsStringSync(text);
  stdout.writeln('What’s New: ${releases.length} versions in ${asset.path}');
}
