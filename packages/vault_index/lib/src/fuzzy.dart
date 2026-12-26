/// Subsequence fuzzy matching for the quick switcher.
///
/// Higher is better: exact ≫ prefix ≫ contiguous substring ≫ scattered subsequence (which begins at a
/// word's start: "bud" isn't in "3 May: Under a dome"); bonuses for matches at the start, at word
/// boundaries (after space `-` `_` `/` `.` and at camel humps) and for consecutive characters; small
/// penalties for gaps and long candidates.
final class FuzzyMatcher {
  FuzzyMatcher(String query) : _query = _lowerRunes(query);

  final List<int> _query;

  /// Per-character lowercase, so positions line up with the original's characters.
  static List<int> _lowerRunes(String s) => [
        for (final r in s.runes) String.fromCharCode(r).toLowerCase().runes.first,
      ];

  double? score(String candidate) {
    if (_query.isEmpty) return 0;
    final original = candidate.runes.toList();
    final chars = _lowerRunes(candidate);
    if (chars.length < _query.length) return null;
    final lengthPenalty = chars.length * 0.01;

    final at = _indexOf(chars, _query);
    if (at == 0 && chars.length == _query.length) return 1000 - lengthPenalty;
    if (at == 0) return 500 + _query.length - lengthPenalty;
    if (at > 0) {
      final boundary = _isBoundary(original, chars, at) ? 50.0 : 0.0;
      return 200 + boundary + _query.length - at * 0.1 - lengthPenalty;
    }

    final hits = _scattered(original, chars);
    if (hits == null) return null;
    var score = 0.0;
    int? last;
    for (final i in hits) {
      var bonus = 1.0;
      if (i == 0) {
        bonus += 6;
      } else if (_isBoundary(original, chars, i)) {
        bonus += 4;
      }
      if (last != null) {
        if (last == i - 1) {
          bonus += 3;
        } else {
          score -= (i - last - 1) * 0.05;
        }
      }
      score += bonus;
      last = i;
    }
    return score - lengthPenalty;
  }

  /// A score from here up is of a whole run of letters, not scattered ones.
  static const runScore = 150.0;

  /// [names] (best first or not) without the scattered matches when a whole run matched: they
  /// would only be noise under it.
  static List<T> withoutNoise<T>(List<T> names, double Function(T name) scoreOf) {
    final runs = [
      for (final n in names)
        if (scoreOf(n) >= runScore) n,
    ];
    return runs.isEmpty ? names : runs;
  }

  /// The query's letters in order in [chars], each the next one there is, from the first word's start
  /// that has them all; null without one.
  List<int>? _scattered(List<int> original, List<int> chars) {
    for (var start = 0; start + _query.length <= chars.length; start++) {
      if (chars[start] != _query.first || !_isBoundary(original, chars, start)) continue;
      final hits = [start];
      for (var i = start + 1; i < chars.length && hits.length < _query.length; i++) {
        if (chars[i] == _query[hits.length]) hits.add(i);
      }
      // A later start has fewer letters after it.
      return hits.length == _query.length ? hits : null;
    }
    return null;
  }

  /// Where the query's letters are in [candidate], as [score] finds them: UTF-16 ranges, letters
  /// side by side in one; none when it doesn't match.
  List<(int, int)> matches(String candidate) {
    if (_query.isEmpty) return const [];
    final chars = _lowerRunes(candidate);
    final hits = <int>[];
    final at = _indexOf(chars, _query);
    if (at >= 0) {
      hits.addAll([for (var i = 0; i < _query.length; i++) at + i]);
    } else {
      final scattered = _scattered(candidate.runes.toList(), chars);
      if (scattered == null) return const [];
      hits.addAll(scattered);
    }
    final ranges = <(int, int)>[];
    var offset = 0, next = 0;
    for (final (i, rune) in candidate.runes.indexed) {
      if (next == hits.length) break;
      final end = offset + (rune > 0xFFFF ? 2 : 1);
      if (i == hits[next]) {
        next++;
        if (ranges.lastOrNull case (final start, final last) when last == offset) {
          ranges.last = (start, end);
        } else {
          ranges.add((offset, end));
        }
      }
      offset = end;
    }
    return ranges;
  }

  static int _indexOf(List<int> hay, List<int> needle) {
    outer:
    for (var i = 0; i + needle.length <= hay.length; i++) {
      for (var k = 0; k < needle.length; k++) {
        if (hay[i + k] != needle[k]) continue outer;
      }
      return i;
    }
    return -1;
  }

  static bool _isBoundary(List<int> original, List<int> lowered, int i) {
    if (i == 0) return true;
    switch (lowered[i - 1]) {
      case 0x20 || 0x2D || 0x5F || 0x2F || 0x2E: // space - _ / .
        return true;
    }
    return _isUpper(original[i]) && _isLower(original[i - 1]);
  }

  static bool _isUpper(int r) {
    final c = String.fromCharCode(r);
    return c != c.toLowerCase() && c == c.toUpperCase();
  }

  static bool _isLower(int r) {
    final c = String.fromCharCode(r);
    return c != c.toUpperCase() && c == c.toLowerCase();
  }
}
