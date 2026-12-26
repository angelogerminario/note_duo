import 'extract.dart';

/// The part of a note under one heading: from the heading to the next heading of the same or a
/// higher level, without surrounding newlines. [heading] matches ignoring case and leading `#`.
/// Null when the note has no such heading.
String? headingSection(String text, String heading) {
  final wanted = heading.replaceFirst(RegExp(r'^#+'), '').trim().toLowerCase();
  final headings = extractMetadata(text).headings;
  final index = headings.indexWhere((h) => h.text.trim().toLowerCase() == wanted);
  if (index < 0) return null;
  final h = headings[index];
  final next = headings.skip(index + 1).where((o) => o.level <= h.level).firstOrNull;
  return text
      .substring(h.range.start, next?.range.start ?? text.length)
      .replaceFirst(RegExp(r'^[\r\n]+'), '')
      .replaceFirst(RegExp(r'[\r\n]+$'), '');
}
