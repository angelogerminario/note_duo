import 'dart:convert';

/// The words of a canvas file (JSON Canvas) for full-text search, one piece a line: text cards'
/// text, group and edge labels, and handwriting's text read into a drawing (`noteduo.ink.text`,
/// CANVAS.md §4 "Drawings"). A drawing's or the pages' own label isn't a word of the canvas.
/// "" for a file that isn't a canvas.
String canvasWords(String text) => readCanvas(text).words;

/// [canvasWords], and whether the canvas is paper: it has pages (CANVAS.md §4 "Paper").
({String words, bool paper}) readCanvas(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return (words: '', paper: false);
  }
  if (json is! Map<String, Object?>) return (words: '', paper: false);
  final words = <String>[];
  var paper = false;
  void add(Object? value) {
    if (value is String && value.trim().isNotEmpty) words.add(value.trim());
  }

  for (final node in (json['nodes'] as List<Object?>?) ?? const []) {
    if (node is! Map<String, Object?>) continue;
    final app = node['noteduo'];
    final ink = app is Map<String, Object?> ? app['ink'] : null;
    final pages = app is Map<String, Object?> ? app['pages'] : null;
    paper |= pages != null;
    add(node['text']);
    if (ink is Map<String, Object?>) {
      add(ink['text']);
    } else if (pages == null) {
      add(node['label']);
    }
  }
  for (final edge in (json['edges'] as List<Object?>?) ?? const []) {
    if (edge is Map<String, Object?>) add(edge['label']);
  }
  return (words: words.join('\n'), paper: paper);
}
