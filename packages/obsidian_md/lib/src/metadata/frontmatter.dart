import '../source_range.dart';
import 'note_metadata.dart';

// A small YAML subset for frontmatter properties: top-level `key: value` entries with scalars,
// quoted strings, flow lists `[a, b]`, block lists (`- a`), block scalars (`|`, `>`) and
// Obsidian's typed values (number, checkbox, date, datetime, null). Nested maps are kept as
// raw text. Edits go through source ranges, never by re-serialising YAML.

/// Properties of a frontmatter block whose source starts at [offset] in the note.
List<Property> parseFrontmatter(String source, int offset) {
  final lines = <SourceRange>[];
  var start = 0;
  while (start < source.length) {
    var nl = source.indexOf('\n', start);
    final next = nl < 0 ? source.length : nl + 1;
    if (nl < 0) nl = source.length;
    final end = nl > start && source.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
    lines.add(SourceRange(start, end));
    start = next;
  }
  // Content lines: between the opening `---` and the closing `---` / `...`.
  final last = lines.length - 2;
  String text(int i) => lines[i].of(source);
  bool indented(String l) => l.startsWith(' ') || l.startsWith('\t');

  final props = <Property>[];
  var i = 1;
  while (i <= last) {
    final line = text(i);
    final trimmed = line.trim();
    final colon = _keyColon(line);
    if (trimmed.isEmpty ||
        trimmed.startsWith('#') ||
        indented(line) ||
        trimmed.startsWith('-') ||
        colon < 0) {
      i++;
      continue;
    }
    final rawKey = line.substring(0, colon).trim();
    final key = _unquote(rawKey) ?? rawKey;
    final rest = _stripComment(line.substring(colon + 1).trim());
    var endLine = i;
    final PropertyValue value;
    if (rest.isEmpty || rest.startsWith('|') || rest.startsWith('>')) {
      final collected = <String>[];
      for (var j = i + 1; j <= last; j++) {
        final l = text(j);
        final t = l.trim();
        if (t.isEmpty) continue;
        if (!(indented(l) || t.startsWith('- ') || t == '-')) break;
        collected.add(t);
        endLine = j;
      }
      if (rest.isNotEmpty) {
        value = TextValue(collected.join(rest.startsWith('|') ? '\n' : ' '));
      } else if (collected.isEmpty) {
        value = const NullValue();
      } else if (collected.every((t) => t.startsWith('-'))) {
        value = ListValue([
          for (final item in collected)
            if (_listItem(item.substring(1).trim()) case final v when v.isNotEmpty) v,
        ]);
      } else {
        value = TextValue(collected.join('\n'));
      }
    } else {
      value = _scalar(rest);
    }
    props.add(Property(key, value, SourceRange(offset + lines[i].start, offset + lines[endLine].end)));
    i = endLine + 1;
  }
  return props;
}

String _listItem(String s) => _unquote(s) ?? _stripComment(s);

/// The `:` ending a key: followed by whitespace or the end of the line.
int _keyColon(String line) {
  for (var k = 0; k < line.length; k++) {
    if (line.codeUnitAt(k) != 0x3A) continue;
    if (k + 1 == line.length || line[k + 1] == ' ' || line[k + 1] == '\t') return k;
  }
  return -1;
}

final _numeric = RegExp(r'^[0-9+\-.eE]+$');
final _hasDigit = RegExp(r'[0-9]');
final _dateTime = RegExp(r'^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}');

PropertyValue _scalar(String s) {
  if (s.startsWith('[') && s.endsWith(']')) return ListValue(_splitFlow(s.substring(1, s.length - 1)));
  final quoted = _unquote(s);
  if (quoted != null) return TextValue(quoted);
  switch (s.toLowerCase()) {
    case 'true':
      return const CheckboxValue(true);
    case 'false':
      return const CheckboxValue(false);
    case 'null' || '~':
      return const NullValue();
  }
  final date = LocalDate.tryParse(s);
  if (date != null) return DateValue(date);
  if (_dateTime.hasMatch(s) && LocalDate.tryParse(s.substring(0, 10)) != null) {
    return DateTimeValue(s);
  }
  if (_numeric.hasMatch(s) && _hasDigit.hasMatch(s)) {
    final n = double.tryParse(s);
    if (n != null) return NumberValue(n);
  }
  return TextValue(s);
}

/// A quoted string's content; null when unquoted.
String? _unquote(String s) {
  if (s.length < 2) return null;
  final f = s[0];
  if ((f != '"' && f != "'") || s[s.length - 1] != f) return null;
  final inner = s.substring(1, s.length - 1);
  return f == '"' ? inner.replaceAll(r'\"', '"').replaceAll(r'\\', r'\') : inner.replaceAll("''", "'");
}

/// Removes a trailing ` # comment` from an unquoted value.
String _stripComment(String s) {
  if (_unquote(s) != null) return s;
  final at = s.indexOf(' #');
  return at < 0 ? s : s.substring(0, at).trim();
}

List<String> _splitFlow(String s) {
  final items = <String>[];
  final current = StringBuffer();
  String? quote;
  for (final ch in s.split('')) {
    if (quote != null) {
      current.write(ch);
      if (ch == quote) quote = null;
    } else if (ch == '"' || ch == "'") {
      quote = ch;
      current.write(ch);
    } else if (ch == ',') {
      items.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  items.add(current.toString());
  return [
    for (final item in items)
      if ((_unquote(item.trim()) ?? item.trim()) case final v when v.isNotEmpty) v,
  ];
}
