import 'package:unorm_dart/unorm_dart.dart' as unorm;
import 'package:vault/vault.dart';

/// Joins list values packed into one TEXT column (U+001F UNIT SEPARATOR).
const listSeparator = '\x1F';

String packList(List<String> values) => values.join(listSeparator);

List<String> unpackList(String? value) =>
    value == null || value.isEmpty ? const [] : value.split(listSeparator);

/// The lookup key of a name: NFC, then lowercased.
String keyOf(String s) => nfc(s).toLowerCase();

/// Escapes `%`, `_` and `\` for `LIKE … ESCAPE '\'`.
String likeEscaped(String value) => value.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');

/// An FTS5 string literal (`"…"`, quotes doubled).
String ftsQuoted(String value) => '"${value.replaceAll('"', '""')}"';

/// `(column = ? OR (column > ? AND column < ?))` arguments for "[key] or under it": every
/// string starting with `key/` sorts after it and before `key0` ('0' follows '/').
List<String> withinArgs(String key) => [key, '$key/', '${key}0'];

String withinSql(String column) => '($column = ? OR ($column > ? AND $column < ?))';

final _wordChar = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);

/// Letters, marks and digits.
bool isWordRune(int rune) {
  if (rune < 0x80) {
    return (rune >= 0x30 && rune <= 0x39) || ((rune | 0x20) >= 0x61 && (rune | 0x20) <= 0x7A);
  }
  return _wordChar.hasMatch(String.fromCharCode(rune));
}

/// Whether a string has a letter or digit (FTS5 makes no token otherwise).
bool hasSearchableCharacters(String value) => value.runes.any(isWordRune);

bool isWhitespaceUnit(int c) =>
    c == 0x20 ||
    (c >= 0x09 && c <= 0x0D) ||
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;

bool _isLineBreak(int c) => c == 0x0A || c == 0x0D || c == 0x85 || c == 0x2028 || c == 0x2029;

/// At most [max] UTF-16 units of [s], never splitting a surrogate pair.
String prefixOf(String s, int max) {
  if (s.length <= max) return s;
  var end = max;
  if (end > 0 && _isHighSurrogate(s.codeUnitAt(end - 1))) end--;
  return s.substring(0, end);
}

bool _isHighSurrogate(int c) => c >= 0xD800 && c <= 0xDBFF;
bool _isLowSurrogate(int c) => c >= 0xDC00 && c <= 0xDFFF;

/// Path pieces stored for one vault path (NFC, lowercased).
final class PathKeys {
  PathKeys(VaultPath path)
      : pathLower = path.key.toLowerCase(),
        folderLower = (path.parent?.key ?? '').toLowerCase(),
        nameLower = path.composed.name.toLowerCase(),
        stemLower = path.composed.stem.toLowerCase();

  final String pathLower, folderLower, nameLower, stemLower;
}

abstract final class LinkText {
  /// Trimmed, and percent-decoded when it has `%` escapes (`My%20Note.md`).
  static String decoded(String target) {
    final t = target.trim();
    if (!t.contains('%')) return t;
    try {
      return Uri.decodeComponent(t);
    } on ArgumentError {
      return t;
    } on FormatException {
      return t;
    }
  }

  /// The lookup key stored with every link: the last path component, lowercased, a trailing
  /// `.md` removed. `Projects/Duo App.md` → `duo app`, `a/b.png` → `b.png`.
  static String key(String target) {
    final parts = decoded(target).split('/').where((p) => p.isNotEmpty);
    var last = parts.isEmpty ? '' : keyOf(parts.last);
    if (last.endsWith('.md')) last = last.substring(0, last.length - 3);
    return last;
  }

  /// A relative path (`./x.md`, `../a/x.md`) joined onto [folder]; null if it leaves the vault.
  static VaultPath? join(VaultPath folder, String relative) {
    final parts = [...folder.components];
    for (final part in relative.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return VaultPath.tryParse(parts.join('/'));
  }

  /// The relative path from [folder] to [path]: `Projects` → `Ideas/x.md` = `../Ideas/x.md`.
  static String relative(VaultPath folder, VaultPath path) {
    final from = folder.composed.components, to = path.composed.components;
    var common = 0;
    while (common < from.length && common < to.length - 1 && from[common] == to[common]) {
      common++;
    }
    return [for (var i = common; i < from.length; i++) '..', ...to.sublist(common)].join('/');
  }
}

abstract final class TextSnippets {
  /// The line holding UTF-16 offset [at], trimmed, capped at [maxLength].
  static String line(String source, int at, {int maxLength = 300}) {
    if (source.isEmpty) return '';
    final (start, end) = _lineAround(source, at.clamp(0, source.length - 1));
    final line = source.substring(start, end).trim();
    return line.length > maxLength ? '${prefixOf(line, maxLength)}…' : line;
  }

  /// About the first [maxLength] characters of plain text, whitespace collapsed, a leading
  /// [title] removed.
  static String excerpt(String plainText, String? title, {int maxLength = 200}) {
    var text = plainText.trim();
    if (title != null && title.isNotEmpty && text.startsWith(title)) {
      text = text.substring(title.length);
    }
    final collapsed = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
    return collapsed.length > maxLength ? '${prefixOf(collapsed, maxLength)}…' : collapsed;
  }

  /// A window of [text] around `[start, end)`, staying on that line.
  static String context(String text, int start, int end, {int radius = 80}) {
    final (lineStart, lineEnd) = _lineAround(text, start);
    var from = start - radius < lineStart ? lineStart : start - radius;
    var to = end + radius > lineEnd ? lineEnd : end + radius;
    if (from > lineStart && _isLowSurrogate(text.codeUnitAt(from))) from--;
    if (to < lineEnd && _isLowSurrogate(text.codeUnitAt(to))) to++;
    return '${from > lineStart ? '…' : ''}${text.substring(from, to).trim()}'
        '${to < lineEnd ? '…' : ''}';
  }

  /// `[start, end)` of the line holding [at], without its line break.
  static (int, int) _lineAround(String s, int at) {
    var p = at;
    if (p < s.length && s.codeUnitAt(p) == 0x0A && p > 0 && s.codeUnitAt(p - 1) == 0x0D) p--;
    var start = p;
    while (start > 0 && !_isLineBreak(s.codeUnitAt(start - 1))) {
      start--;
    }
    var end = p;
    while (end < s.length && !_isLineBreak(s.codeUnitAt(end))) {
      end++;
    }
    return (start, end);
  }
}

/// [text] folded for matching that ignores case and diacritics, with a map back to [text]'s
/// UTF-16 offsets.
final class FoldedText {
  FoldedText(this.text) {
    final out = StringBuffer();
    var i = 0;
    while (i < text.length) {
      final rune = text.codeUnitAt(i);
      final isPair = _isHighSurrogate(rune) && i + 1 < text.length && _isLowSurrogate(text.codeUnitAt(i + 1));
      final r = isPair ? 0x10000 + ((rune - 0xD800) << 10) + (text.codeUnitAt(i + 1) - 0xDC00) : rune;
      final next = i + (isPair ? 2 : 1);
      final f = fold(r);
      if (f.isEmpty) {
        // A lone combining mark belongs to the character before it.
        if (_ends.isNotEmpty) _ends[_ends.length - 1] = next;
      } else {
        out.write(f);
        for (var k = 0; k < f.length; k++) {
          _starts.add(i);
          _ends.add(next);
        }
      }
      i = next;
    }
    folded = out.toString();
  }

  final String text;
  late final String folded;
  final _starts = <int>[], _ends = <int>[];

  static final _cache = <int, String>{};
  static final _mark = RegExp(r'\p{M}', unicode: true);

  /// One character, lowercased, accents dropped (`É` → `e`).
  static String fold(int rune) {
    if (rune < 0x80) return String.fromCharCode(rune >= 0x41 && rune <= 0x5A ? rune + 32 : rune);
    return _cache[rune] ??=
        unorm.nfd(String.fromCharCode(rune)).replaceAll(_mark, '').toLowerCase();
  }

  static String foldString(String s) => FoldedText(s).folded;

  /// Ranges of [text] where [term] occurs, ignoring case and diacritics, on word boundaries.
  List<(int, int)> wordOccurrences(String term) {
    final needle = foldString(term);
    final found = <(int, int)>[];
    if (needle.isEmpty) return found;
    var from = 0;
    while (true) {
      final at = folded.indexOf(needle, from);
      if (at < 0) break;
      final start = _starts[at], end = _ends[at + needle.length - 1];
      if (_boundaryBefore(start) && _boundaryAfter(end)) found.add((start, end));
      from = at + 1;
    }
    return found;
  }

  bool _boundaryBefore(int at) {
    if (at == 0) return true;
    var i = at - 1;
    if (_isLowSurrogate(text.codeUnitAt(i)) && i > 0) i--;
    return !isWordRune(_runeAt(i));
  }

  bool _boundaryAfter(int at) => at >= text.length || !isWordRune(_runeAt(at));

  int _runeAt(int i) {
    final c = text.codeUnitAt(i);
    if (_isHighSurrogate(c) && i + 1 < text.length && _isLowSurrogate(text.codeUnitAt(i + 1))) {
      return 0x10000 + ((c - 0xD800) << 10) + (text.codeUnitAt(i + 1) - 0xDC00);
    }
    return c;
  }
}
