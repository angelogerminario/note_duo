// Pure Dart: `tool/release_notes.dart` writes with it what the app reads.
import 'dart:convert';

/// A version of the app and what was new in it.
typedef Release = ({String version, DateTime? date, List<String> lines});

/// The lines of a release's [notes] (`docs/releases/<version>.md`: `- …` each), without their dashes.
List<String> releaseLines(String notes) => [
  for (final line in notes.split('\n'))
    if (line.replaceFirst(RegExp(r'^\s*[-*•]\s+'), '').trim() case final words when words.isNotEmpty) words,
];

/// Orders versions by their numbers: 0.1.10 is after 0.1.9. What isn't a number counts as 0.
int compareVersions(String a, String b) {
  List<int> numbers(String version) => [for (final part in version.split('.')) int.tryParse(part) ?? 0];
  final x = numbers(a), y = numbers(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final order = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (order != 0) return order;
  }
  return 0;
}

/// `assets/release_notes.json`: every version, the newest first, a line of the file for each thing
/// that is new.
String encodeReleases(List<Release> releases) {
  final sorted = [...releases]..sort((a, b) => compareVersions(b.version, a.version));
  return '${const JsonEncoder.withIndent('  ').convert([
    for (final r in sorted) {'version': r.version, 'date': ?r.date?.toIso8601String().substring(0, 10), 'lines': r.lines},
  ])}\n';
}

List<Release> decodeReleases(String json) => [
  for (final r in (jsonDecode(json) as List).cast<Map<String, Object?>>())
    (
      version: r['version']! as String,
      date: DateTime.tryParse(r['date'] as String? ?? ''),
      lines: (r['lines']! as List).cast<String>(),
    ),
];
