import '../chars.dart';
import 'entities.g.dart';

/// [s] with Markdown's backslash escapes (CommonMark §2.4: a `\` before ASCII punctuation goes,
/// any other `\` stays) and character references (§2.5: `&amp;`, `&#35;`, `&#x22;`) resolved.
/// For values read out of the source (a link's destination when opened, its title, a fence's
/// language); the source keeps them as written.
String unescapeMarkdown(String s) {
  if (!s.contains(r'\') && !s.contains('&')) return s;
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c == backslash && i + 1 < s.length && isAsciiPunct(s.codeUnitAt(i + 1))) {
      i++;
      out.writeCharCode(s.codeUnitAt(i));
    } else if (c == amp && entityAt(s, i, s.length) != null) {
      final (text, next) = entityAt(s, i, s.length)!;
      out.write(text);
      i = next - 1;
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// The character reference starting at `s[p]` (CommonMark §2.5) before [end]: what it stands
/// for and where it ends. A name from the HTML standard's list (`&copy;`), a decimal
/// (`&#169;`, 1–7 digits) or hex one (`&#xA9;`, 1–6 digits), always with its `;`; a number
/// that is no character (0, a surrogate, past U+10FFFF) stands for U+FFFD. Null when there is
/// none.
(String, int)? entityAt(String s, int p, int end) {
  if (p + 3 > end || s.codeUnitAt(p) != amp) return null;
  var i = p + 1;
  if (s.codeUnitAt(i) == hash) {
    i++;
    final hex = i < end && (s.codeUnitAt(i) == 0x78 || s.codeUnitAt(i) == 0x58); // x, X
    if (hex) i++;
    final from = i;
    var value = 0;
    while (i < end && i - from < (hex ? 6 : 7)) {
      final d = _digit(s.codeUnitAt(i), hex);
      if (d < 0) break;
      value = value * (hex ? 16 : 10) + d;
      i++;
    }
    if (i == from || i >= end || s.codeUnitAt(i) != semicolon) return null;
    if (value == 0 || value > 0x10FFFF || (value >= 0xD800 && value <= 0xDFFF)) value = 0xFFFD;
    return (String.fromCharCode(value), i + 1);
  }
  final from = i;
  while (i < end && i - from < 32 && _isAlnum(s.codeUnitAt(i))) {
    i++;
  }
  if (i == from || i >= end || s.codeUnitAt(i) != semicolon) return null;
  final text = htmlEntities[s.substring(from, i)];
  return text == null ? null : (text, i + 1);
}

int _digit(int c, bool hex) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (!hex) return -1;
  final l = c | 0x20;
  return l >= 0x61 && l <= 0x66 ? l - 0x61 + 10 : -1;
}

bool _isAlnum(int c) => (c >= 0x30 && c <= 0x39) || ((c | 0x20) >= 0x61 && (c | 0x20) <= 0x7A);
