import 'dart:convert';

// JSON values are plain Dart values (`Map<String, Object?>`, `List<Object?>`, `String`, `num`,
// `bool`, `null`). Dart maps keep insertion order, so a canvas is written back with every key,
// known or not, where it was. The writer is our own: it writes what JavaScript's
// `JSON.stringify` (Obsidian) writes, so values we don't touch come back byte for byte.

/// A JSON object as read: keys in file order.
typedef JsonObject = Map<String, Object?>;

/// Parses JSON text; a byte order mark at the start is skipped.
/// Throws a [FormatException] for anything that isn't JSON, or that nests deeper than [_deepest]
/// (what reads it goes in level by level and would run out of stack).
Object? parseJson(String text) {
  _checkDepth(text);
  return jsonDecode(text.startsWith('﻿') ? text.substring(1) : text);
}

const _deepest = 500;

void _checkDepth(String text) {
  var depth = 0, quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (quoted) {
      if (c == 0x5C) i++;
      if (c == 0x22) quoted = false;
    } else if (c == 0x22) {
      quoted = true;
    } else if (c == 0x5B || c == 0x7B) {
      if (++depth > _deepest) throw const FormatException('Nested too deep');
    } else if (c == 0x5D || c == 0x7D) {
      depth--;
    }
  }
}

/// Whether [text] is empty or only JSON whitespace (Obsidian makes new canvases as empty files).
bool isBlankJson(String text) {
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c != 0x20 && c != 0x0A && c != 0x0D && c != 0x09) return false;
  }
  return true;
}

/// One line, no spaces: `{"a":1,"b":[true,null]}`.
String compactJson(Object? value) {
  final out = StringBuffer();
  writeJson(value, out);
  return out.toString();
}

void writeJson(Object? value, StringBuffer out) {
  switch (value) {
    case null:
      out.write('null');
    case final bool b:
      out.write(b ? 'true' : 'false');
    case final num n:
      out.write(formatJsonNumber(n));
    case final String s:
      writeJsonString(s, out);
    case final List<Object?> items:
      out.write('[');
      for (var i = 0; i < items.length; i++) {
        if (i > 0) out.write(',');
        writeJson(items[i], out);
      }
      out.write(']');
    case final Map<String, Object?> object:
      out.write('{');
      var first = true;
      for (final MapEntry(:key, value: item) in object.entries) {
        if (!first) out.write(',');
        first = false;
        writeJsonString(key, out);
        out.write(':');
        writeJson(item, out);
      }
      out.write('}');
    default:
      throw ArgumentError.value(value, 'value', 'not a JSON value');
  }
}

/// Numbers as JavaScript prints them: whole numbers without a fraction, the shortest digits that
/// read back the same otherwise. Infinity and NaN (not JSON) become 0.
String formatJsonNumber(num n) {
  if (n is int) return '$n';
  final d = n.toDouble();
  if (!d.isFinite) return '0';
  if (d == d.roundToDouble() && d.abs() < 1e21) return BigInt.from(d).toString();
  return d.toString();
}

/// A string as `JSON.stringify` writes it: `"` `\` and control characters escaped (the short
/// forms where JSON has one), lone surrogates as `\udxxx`, everything else as it is.
void writeJsonString(String s, StringBuffer out) {
  out.write('"');
  var start = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    String? escape;
    if (c < 0x20 || c == 0x22 || c == 0x5C) {
      escape = switch (c) {
        0x22 => r'\"',
        0x5C => r'\\',
        0x08 => r'\b',
        0x0C => r'\f',
        0x0A => r'\n',
        0x0D => r'\r',
        0x09 => r'\t',
        _ => _unicodeEscape(c),
      };
    } else if (c >= 0xD800 && c <= 0xDFFF) {
      final isPair = c <= 0xDBFF
          ? i + 1 < s.length && _isLow(s.codeUnitAt(i + 1))
          : i > 0 && _isHigh(s.codeUnitAt(i - 1));
      if (!isPair) escape = _unicodeEscape(c);
    }
    if (escape != null) {
      out
        ..write(s.substring(start, i))
        ..write(escape);
      start = i + 1;
    }
  }
  out
    ..write(s.substring(start))
    ..write('"');
}

bool _isHigh(int c) => c >= 0xD800 && c <= 0xDBFF;
bool _isLow(int c) => c >= 0xDC00 && c <= 0xDFFF;
String _unicodeEscape(int c) => '\\u${c.toRadixString(16).padLeft(4, '0')}';

/// Stands for a key that isn't there (a JSON `null` is a value).
const Object absentJson = _Absent();

final class _Absent {
  const _Absent();
}

/// The value at [key], or [absentJson].
Object? jsonValue(JsonObject object, String key) => object.containsKey(key) ? object[key] : absentJson;

/// Deep equality of JSON values. Objects compare as JSON does: by keys and values, in any order.
bool jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is num && b is num) return a == b;
  if (a is List<Object?> && b is List<Object?>) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map<String, Object?> && b is Map<String, Object?>) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      if (!b.containsKey(key) || !jsonEquals(value, b[key])) return false;
    }
    return true;
  }
  return a == b;
}

String? jsonString(JsonObject object, String key) {
  final value = object[key];
  return value is String ? value : null;
}

/// Null for `1e999` too: it reads as infinity, which can't be drawn. A number past any canvas is cut to
/// [_farthest].
double? jsonNumber(JsonObject object, String key) {
  final value = object[key];
  return value is num && value.isFinite ? value.toDouble().clamp(-_farthest, _farthest) : null;
}

/// Milliseconds since 1970 fit.
const _farthest = 1e15;

JsonObject? jsonObject(Object? value) => value is Map<String, Object?> ? value : null;
