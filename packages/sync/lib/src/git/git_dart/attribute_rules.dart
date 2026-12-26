// .gitattributes read by git's own rules (gitattributes(5), wildmatch.c). git_dart's reader leaves out
// macros (`[attr]`), quoted names and classes like `[[:space:]]`, and lets a folder's rule cover what is in
// it, which git doesn't: a note git would encrypt was stored readable.
import 'dart:convert';

import 'package:git_dart/git_dart.dart' show AttributeRule, Attributes;

/// The rules of one `.gitattributes`, [text], in the folder [base] ("" = root); a later one wins. Its macros go
/// into [macros], which only the root's file and `.git/info/attributes` may add to.
List<AttributeRule> readAttributeRules(
  String text, {
  String base = '',
  required Map<String, Map<String, Object?>> macros,
  bool ignoreCase = false,
}) {
  final rules = <AttributeRule>[];
  if (text.startsWith('\ufeff')) text = text.substring(1);
  for (final line in text.split('\n')) {
    if (utf8.encode(line).length >= _longestLine) continue;
    final (:name, :rest, :quoted) = _split(line) ?? (name: '', rest: '', quoted: false);
    if (name.isEmpty) continue;
    final macro = !quoted && name.startsWith('[attr]');
    final attributes = _attributes(rest);
    if (attributes == null) continue;
    if (macro) {
      if (base.isEmpty && _isName(name.substring(6))) macros[name.substring(6)] = attributes;
      continue;
    }
    if (attributes.isEmpty || name.startsWith('!')) continue; // git refuses a pattern that begins with !
    final matcher = _matcher(name, ignoreCase: ignoreCase);
    if (matcher != null) rules.add(AttributeRule(matcher: matcher, base: base, attributes: attributes, source: line));
  }
  return rules;
}

/// The rules in force, resolved as git does: from the last line and its last word back, the first to name an
/// attribute decides it, and only a macro that is set brings its own.
final class GitAttributes extends Attributes {
  GitAttributes({super.autocrlf, super.eol, Map<String, Map<String, Object?>>? macros})
      : macros = macros ?? builtInMacros();

  final Map<String, Map<String, Object?>> macros;

  @override
  Map<String, Object?> forPath(String path) {
    final out = <String, Object?>{};
    for (final rule in rules.reversed) {
      if (rule.base.isNotEmpty && !path.startsWith('${rule.base}/')) continue;
      if (rule.matcher.hasMatch(rule.base.isEmpty ? path : path.substring(rule.base.length + 1))) {
        _fill(out, rule.attributes);
      }
    }
    return out;
  }

  void _fill(Map<String, Object?> out, Map<String, Object?> attributes) {
    for (final MapEntry(key: name, :value) in attributes.entries.toList().reversed) {
      if (out.containsKey(name)) continue;
      out[name] = value;
      if (value == true) _fill(out, macros[name] ?? const {});
    }
  }
}

/// `binary`, the one macro git brings itself.
Map<String, Map<String, Object?>> builtInMacros() => {
      'binary': {'diff': false, 'merge': false, 'text': false},
    };

/// Git leaves out longer lines.
const _longestLine = 2048;

final _space = RegExp(r'[ \t\r]+');

bool _isName(String name) => RegExp(r'^[A-Za-z0-9_.][-A-Za-z0-9_.]*$').hasMatch(name);

({String name, String rest, bool quoted})? _split(String line) {
  final text = line.replaceFirst(RegExp(r'^[ \t\r]+'), '');
  if (text.isEmpty || text.startsWith('#')) return null;
  if (text.startsWith('"')) {
    if (_unquote(text) case (final name, final end)) return (name: name, rest: text.substring(end), quoted: true);
  }
  if (text.startsWith('[attr]')) {
    final parts = text.substring(6).trimLeft().split(_space);
    return (name: '[attr]${parts.first}', rest: parts.skip(1).join(' '), quoted: false);
  }
  final end = text.indexOf(_space);
  return end < 0
      ? (name: text, rest: '', quoted: false)
      : (name: text.substring(0, end), rest: text.substring(end), quoted: false);
}

/// A name in git's quotes (C escapes, octal bytes) and where it ends; null when they don't close.
(String, int)? _unquote(String text) {
  const escapes = {'a': 7, 'b': 8, 'f': 12, 'n': 10, 'r': 13, 't': 9, 'v': 11, r'\': 92, '"': 34};
  final bytes = <int>[];
  for (var i = 1; i < text.length; i++) {
    final c = text[i];
    if (c == '"') return (utf8.decode(bytes, allowMalformed: true), i + 1);
    if (c != r'\') {
      final rune = text.substring(i).runes.first;
      bytes.addAll(utf8.encode(String.fromCharCode(rune)));
      if (rune > 0xffff) i++;
      continue;
    }
    if (++i >= text.length) return null;
    if (escapes[text[i]] case final byte?) {
      bytes.add(byte);
    } else if (RegExp(r'^[0-3][0-7]{2}').hasMatch(text.substring(i))) {
      bytes.add(int.parse(text.substring(i, i + 3), radix: 8));
      i += 2;
    } else {
      return null;
    }
  }
  return null;
}

/// What a line's words say, in their order; null when one of them is no attribute: git leaves out the whole
/// line.
Map<String, Object?>? _attributes(String rest) {
  final out = <String, Object?>{};
  for (final word in rest.split(_space)) {
    if (word.isEmpty) continue;
    final off = word.startsWith('-') || word.startsWith('!');
    final equals = off ? -1 : word.indexOf('=');
    final name = off ? word.substring(1) : (equals < 0 ? word : word.substring(0, equals));
    if (!_isName(name)) return null;
    // Put last again: the later word of a line wins.
    out.remove(name);
    out[name] = off ? (word.startsWith('-') ? false : null) : (equals < 0 ? true : word.substring(equals + 1));
  }
  return out;
}

/// The files a pattern means, their paths taken from its `.gitattributes`' folder; null when it means none.
RegExp? _matcher(String pattern, {required bool ignoreCase}) {
  if (pattern.endsWith('/')) return null; // only the folder itself, which has no attributes git uses
  final anchored = pattern.contains('/');
  final glob = _glob(anchored && pattern.startsWith('/') ? pattern.substring(1) : pattern, paths: anchored);
  if (glob == null) return null;
  try {
    return RegExp(anchored ? '^$glob\$' : '^(?:.*/)?$glob\$', caseSensitive: !ignoreCase, dotAll: true, unicode: true);
  } on FormatException {
    return null;
  }
}

const _classes = {
  'alnum': 'A-Za-z0-9', 'alpha': 'A-Za-z', 'blank': r' \t', 'cntrl': r'\x00-\x1f\x7f', 'digit': '0-9', //
  'graph': r'\x21-\x7e', 'lower': 'a-z', 'print': r'\x20-\x7e', 'punct': r'\x21-\x2f\x3a-\x40\x5b-\x60\x7b-\x7e',
  'space': r' \t\n\r\f\v', 'upper': 'A-Z', 'xdigit': 'A-Fa-f0-9',
};

/// Git's wildmatch as a regular expression. With [paths], `*` stops at a `/` and `**` between slashes doesn't.
String? _glob(String glob, {required bool paths}) {
  final out = StringBuffer();
  final runes = glob.runes.map(String.fromCharCode).toList();
  String at(int i) => i >= 0 && i < runes.length ? runes[i] : '';
  var i = 0;
  while (i < runes.length) {
    final c = runes[i];
    switch (c) {
      case '*':
        var end = i;
        while (at(end) == '*') {
          end++;
        }
        final wide = end - i >= 2 && (i == 0 || at(i - 1) == '/') && (end == runes.length || at(end) == '/');
        if (wide && at(end) == '/') {
          out.write('(?:.*/)?');
          end++;
        } else {
          out.write(wide || !paths ? '.*' : '[^/]*');
        }
        i = end;
        continue;
      case '?':
        out.write('[^/]');
      case r'\':
        if (++i >= runes.length) return null;
        out.write(RegExp.escape(runes[i]));
      case '[':
        final set = StringBuffer();
        var j = i + 1;
        final not = at(j) == '!' || at(j) == '^';
        if (not) j++;
        for (final first = j; at(j) != ']' || j == first; j++) {
          if (j >= runes.length) return null;
          if (at(j) == '[' && at(j + 1) == ':') {
            final close = glob.runes.isEmpty ? -1 : _closing(runes, j + 2);
            if (close < 0) return null;
            final known = _classes[runes.sublist(j + 2, close).join()];
            if (known == null) return null;
            set.write(known);
            j = close + 1;
            continue;
          }
          if (at(j) == '-' && j > first && at(j + 1) != ']' && at(j + 1) != '') {
            set.write('-');
            continue;
          }
          if (at(j) == r'\') j++;
          if (j >= runes.length) return null;
          set.write(_inSet(runes[j]));
        }
        out.write('(?!/)[${not ? '^' : ''}$set]');
        i = j;
      default:
        out.write(RegExp.escape(c));
    }
    i++;
  }
  return out.toString();
}

/// Where the `:]` of a class begins, from [i]; -1 without one.
int _closing(List<String> runes, int i) {
  for (; i + 1 < runes.length; i++) {
    if (runes[i] == ':' && runes[i + 1] == ']') return i;
  }
  return -1;
}

String _inSet(String c) => r'\]^-[/'.contains(c) ? '\\$c' : c;
