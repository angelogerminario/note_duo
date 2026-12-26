import 'dart:typed_data';

import 'package:characters/characters.dart';

// Myers diff over token lists (words or lines). Used by the three-way text merge (sync), the
// conflict view (two-way blocks) and the editor (a note changed elsewhere applied as small edits).

/// How text is cut into tokens before diffing.
enum DiffGranularity {
  /// Runs of letters/digits/`_`, runs of spaces/tabs, single line breaks, single other characters
  /// (grapheme clusters). Two edits in one paragraph merge unless they touch the same words.
  words,

  /// Whole lines including their line break (`\r\n` is one break).
  lines,
}

/// One changed region: old tokens `[oldStart, oldEnd)` became new tokens `[newStart, newEnd)`.
final class DiffHunk {
  const DiffHunk(this.oldStart, this.oldEnd, this.newStart, this.newEnd)
      : assert(oldStart <= oldEnd && newStart <= newEnd);

  final int oldStart, oldEnd, newStart, newEnd;

  @override
  bool operator ==(Object other) =>
      other is DiffHunk &&
      other.oldStart == oldStart &&
      other.oldEnd == oldEnd &&
      other.newStart == newStart &&
      other.newEnd == newEnd;

  @override
  int get hashCode => Object.hash(oldStart, oldEnd, newStart, newEnd);

  @override
  String toString() => 'DiffHunk([$oldStart..$oldEnd) → [$newStart..$newEnd))';
}

abstract final class TokenDiff {
  /// Above this many edit steps the diff gives up (the merge then tries lines, then one hunk
  /// for the changed middle). Keeps memory bounded: the trace is O(D²).
  static const maxEditSteps = 1200;

  /// Splits [text] into tokens; joining them gives back [text] exactly.
  static List<String> tokenize(String text, DiffGranularity granularity) => switch (granularity) {
        DiffGranularity.words => _words(text),
        DiffGranularity.lines => _lines(text),
      };

  /// Hunks turning [before] into [after], in order. Equal inputs give none. When the diff would take
  /// more than [maxEditSteps], one hunk covers everything between the common prefix and suffix.
  static List<DiffHunk> diff(List<String> before, List<String> after) {
    final [a, b] = internTokens([before, after]);
    return diffTokenIds(a, b) ?? [_trimmed(a, b)];
  }

  /// Tokens of both texts and the hunks between them.
  static ({List<String> before, List<String> after, List<DiffHunk> hunks}) diffTexts(
      String before, String after, DiffGranularity granularity) {
    final a = tokenize(before, granularity), b = tokenize(after, granularity);
    return (before: a, after: b, hunks: diff(a, b));
  }

  static List<String> _lines(String text) {
    final out = <String>[];
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (!_isNewline(c)) continue;
      if (c == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) i++;
      out.add(text.substring(start, i + 1));
      start = i + 1;
    }
    if (start < text.length) out.add(text.substring(start));
    return out;
  }

  static List<String> _words(String text) {
    final out = <String>[];
    var start = 0, offset = 0;
    _Kind? current;
    for (final character in text.characters) {
      final kind = _kind(character);
      if (kind != current || kind == _Kind.other) {
        if (offset > start) out.add(text.substring(start, offset));
        start = offset;
        current = kind;
      }
      offset += character.length;
    }
    if (offset > start) out.add(text.substring(start));
    return out;
  }

  /// Line breaks (Unicode's): LF, VT, FF, CR, NEL, LS, PS.
  static bool _isNewline(int c) => (c >= 0x0A && c <= 0x0D) || c == 0x85 || c == 0x2028 || c == 0x2029;

  static final _wordStart = RegExp(r'^[\p{Alphabetic}\p{N}]', unicode: true);

  /// The kind of a grapheme cluster, from its first code point.
  static _Kind _kind(String character) {
    final c = character.codeUnitAt(0);
    if (c < 0x80) {
      if ((c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F) {
        return _Kind.word;
      }
      return c == 0x20 || c == 0x09 ? _Kind.space : _Kind.other;
    }
    return _wordStart.hasMatch(character) ? _Kind.word : _Kind.other;
  }
}

enum _Kind { word, space, other }

/// The token lists as ids (equal tokens get equal ids across all lists), so diffs compare ints.
List<Int32List> internTokens(List<List<String>> lists) {
  final ids = <String, int>{};
  return [
    for (final tokens in lists)
      Int32List.fromList([for (final token in tokens) ids.putIfAbsent(token, () => ids.length)]),
  ];
}

/// Myers' greedy algorithm on the middle left after trimming the common prefix and suffix.
/// Null when it needs more than [TokenDiff.maxEditSteps] steps.
List<DiffHunk>? diffTokenIds(List<int> a, List<int> b) {
  final mid = _trimmed(a, b);
  final x0 = mid.oldStart, y0 = mid.newStart;
  final n = mid.oldEnd - x0, m = mid.newEnd - y0;
  if (n == 0 && m == 0) return const [];
  if (n == 0 || m == 0) return [mid];
  const maxSteps = TokenDiff.maxEditSteps;
  final maxD = n + m < maxSteps ? n + m : maxSteps;
  final offset = maxD + 1;
  final v = Int32List(2 * maxD + 3);
  final trace = <Int32List>[]; // trace[d]: v before step d, k in -d...d at index k + d
  var found = false;
  outer:
  for (var d = 0; d <= maxD; d++) {
    trace.add(Int32List.fromList(Int32List.sublistView(v, offset - d, offset + d + 1)));
    for (var k = -d; k <= d; k += 2) {
      var x = k == -d || (k != d && v[offset + k - 1] < v[offset + k + 1])
          ? v[offset + k + 1]
          : v[offset + k - 1] + 1;
      var y = x - k;
      while (x < n && y < m && a[x0 + x] == b[y0 + y]) {
        x++;
        y++;
      }
      v[offset + k] = x;
      if (x >= n && y >= m) {
        found = true;
        break outer;
      }
    }
  }
  if (!found) return null;

  // Walk back through the trace collecting the matched token pairs (last first), then turn the
  // gaps between matches into hunks.
  var x = n, y = m;
  final matchX = <int>[], matchY = <int>[];
  for (var d = trace.length - 1; d >= 0; d--) {
    final vd = trace[d];
    final k = x - y;
    final int prevK;
    if (d == 0) {
      prevK = 0;
    } else if (k == -d || (k != d && vd[k - 1 + d] < vd[k + 1 + d])) {
      prevK = k + 1;
    } else {
      prevK = k - 1;
    }
    final prevX = d == 0 ? 0 : vd[prevK + d];
    final prevY = prevX - prevK;
    while (x > prevX && y > prevY) {
      x--;
      y--;
      matchX.add(x);
      matchY.add(y);
    }
    if (d > 0) {
      x = prevX;
      y = prevY;
    }
  }

  final hunks = <DiffHunk>[];
  var ox = 0, oy = 0;
  for (var i = matchX.length - 1; i >= 0; i--) {
    final mx = matchX[i], my = matchY[i];
    if (mx > ox || my > oy) hunks.add(DiffHunk(x0 + ox, x0 + mx, y0 + oy, y0 + my));
    ox = mx + 1;
    oy = my + 1;
  }
  if (ox < n || oy < m) hunks.add(DiffHunk(x0 + ox, x0 + n, y0 + oy, y0 + m));
  return hunks;
}

/// Everything between the common prefix and suffix, as one hunk.
DiffHunk _trimmed(List<int> a, List<int> b) {
  var p = 0;
  while (p < a.length && p < b.length && a[p] == b[p]) {
    p++;
  }
  var s = 0;
  while (s < a.length - p && s < b.length - p && a[a.length - 1 - s] == b[b.length - 1 - s]) {
    s++;
  }
  return DiffHunk(p, a.length - s, p, b.length - s);
}
