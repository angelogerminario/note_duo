import 'dart:math' as math;
import 'dart:typed_data';

import 'text_merge.dart';
import 'token_diff.dart';

// Two versions of a text compared for reading: line by line, and word by word inside a line that
// was changed. The conflict view and the version history show it.

/// What became of a line or of some words, from the version before to the one after.
enum TextChangeKind {
  same,
  added,
  removed,

  /// A line both versions have, some of its words changed.
  edited,
}

/// Some words of a line, in one piece.
final class ChangePiece {
  const ChangePiece(this.kind, this.text);

  /// Never [TextChangeKind.edited].
  final TextChangeKind kind;
  final String text;

  @override
  bool operator ==(Object other) => other is ChangePiece && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => '${kind.name}("$text")';
}

/// One line, without its line break: its Markdown marker in each version (`## `, `- [ ] `; empty
/// where it has none, null where the version doesn't have the line) and the words after it.
final class ChangedLine {
  const ChangedLine(this.kind, {required this.before, required this.after, required this.pieces});

  final TextChangeKind kind;
  final String? before, after;
  final List<ChangePiece> pieces;

  /// Whether the two versions mark the line differently (a to-do ticked, a heading one level down).
  bool get markerChanged => before != null && after != null && before != after;

  /// The line as one version has it: without the words only the other has.
  ChangedLine? side({required bool after}) {
    final marker = after ? this.after : before;
    if (marker == null) return null;
    final other = after ? TextChangeKind.removed : TextChangeKind.added;
    return ChangedLine(
      kind,
      before: before,
      after: this.after,
      pieces: [
        for (final piece in pieces)
          if (piece.kind != other) piece,
      ],
    );
  }

  @override
  String toString() => 'ChangedLine(${kind.name}, "$before" → "$after", $pieces)';
}

/// Every line of both versions in reading order, a removed line before the one in its place.
final class TextChanges {
  const TextChanges(this.lines, {required this.added, required this.removed});

  factory TextChanges.between(String before, String after) {
    final lines = <ChangedLine>[];
    for (final block in TextMerge.blocks(before, after)) {
      switch (block) {
        case SameBlock(:final text):
          for (final line in _lines(text)) {
            lines.add(
              ChangedLine(
                TextChangeKind.same,
                before: line.marker,
                after: line.marker,
                pieces: [if (line.body.isNotEmpty) ChangePiece(TextChangeKind.same, line.body)],
              ),
            );
          }
        case DifferentBlock(:final mine, :final theirs):
          lines.addAll(_compared(_lines(mine), _lines(theirs)));
      }
    }
    var added = 0, removed = 0;
    for (final line in lines) {
      for (final piece in line.pieces) {
        if (piece.kind == TextChangeKind.added) added += _wordCount(piece.text);
        if (piece.kind == TextChangeKind.removed) removed += _wordCount(piece.text);
      }
    }
    return TextChanges(lines, added: added, removed: removed);
  }

  final List<ChangedLine> lines;

  /// How many words came and went.
  final int added, removed;

  bool get isEmpty => lines.every((line) => line.kind == TextChangeKind.same);
}

/// A line cut into its Markdown marker and the rest.
final class _Line {
  _Line(String text) : this._(_marker.firstMatch(text)?.group(0) ?? '', text);

  _Line._(this.marker, String text) : body = text.substring(marker.length);

  /// Quote bars, then a heading's, a list item's or a to-do's mark.
  static final _marker = RegExp(
    r'^[ \t]*(?:>[ \t]?)*[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+(?:\[.\][ \t]+)?|\d{1,9}[.)][ \t]+)?',
  );

  final String marker, body;

  late final words = _countWords(body);

  /// How much two lines share, 0 to 1: their common words, twice over all their words.
  double likeness(_Line other) {
    if (body == other.body) return 1;
    final all = words.total + other.words.total;
    if (all == 0) return 0;
    var common = 0;
    for (final MapEntry(:key, :value) in words.each.entries) {
      common += math.min(value, other.words.each[key] ?? 0);
    }
    return 2 * common / all;
  }
}

List<_Line> _lines(String text) => [
  for (final line in TokenDiff.tokenize(text, DiffGranularity.lines)) _Line(line.replaceFirst(_break, '')),
];

final _break = RegExp('(?:\r\n|[\n\u000B\u000C\r\u0085\u2028\u2029])\$');

/// Lines that share less than this are another line, not the same one edited.
const _alike = 0.4;

/// Lines that differ: those alike are the same line edited (in order, the pairs that share the
/// most), the rest removed or added whole.
Iterable<ChangedLine> _compared(List<_Line> before, List<_Line> after) sync* {
  ChangedLine removed(_Line line) => ChangedLine(
    TextChangeKind.removed,
    before: line.marker,
    after: null,
    pieces: [if (line.body.isNotEmpty) ChangePiece(TextChangeKind.removed, line.body)],
  );
  ChangedLine added(_Line line) => ChangedLine(
    TextChangeKind.added,
    before: null,
    after: line.marker,
    pieces: [if (line.body.isNotEmpty) ChangePiece(TextChangeKind.added, line.body)],
  );
  var i = 0, j = 0;
  for (final (x, y) in _pairs(before, after)) {
    yield* before.sublist(i, x).map(removed);
    yield* after.sublist(j, y).map(added);
    final a = before[x], b = after[y];
    final pieces = _pieces(a.body, b.body);
    final same = a.marker == b.marker && a.body == b.body; // only the line break differs
    yield ChangedLine(
      same ? TextChangeKind.same : TextChangeKind.edited,
      before: a.marker,
      after: b.marker,
      pieces: pieces,
    );
    i = x + 1;
    j = y + 1;
  }
  yield* before.sublist(i).map(removed);
  yield* after.sublist(j).map(added);
}

/// Which lines of [a] became which of [b]: in order, sharing the most in all. Two big blocks (a
/// text replaced by another) aren't paired: a table of all their pairs would cost too much.
List<(int, int)> _pairs(List<_Line> a, List<_Line> b) {
  final n = a.length, m = b.length;
  if (n == 0 || m == 0 || n * m > 40000) return const [];
  final width = m + 1;
  final best = Float64List((n + 1) * width), likeness = Float64List(n * m);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      final alike = likeness[i * m + j] = a[i].likeness(b[j]);
      var top = math.max(best[(i + 1) * width + j], best[i * width + j + 1]);
      if (alike >= _alike) top = math.max(top, alike + best[(i + 1) * width + j + 1]);
      best[i * width + j] = top;
    }
  }
  final out = <(int, int)>[];
  var i = 0, j = 0;
  while (i < n && j < m) {
    final alike = likeness[i * m + j], here = best[i * width + j];
    if (alike >= _alike && here == alike + best[(i + 1) * width + j + 1]) {
      out.add((i++, j++));
    } else if (here == best[(i + 1) * width + j]) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}

/// [before] and [after] as pieces: the words both have, those that went, those that came.
List<ChangePiece> _pieces(String before, String after) {
  if (before == after) return [if (before.isNotEmpty) ChangePiece(TextChangeKind.same, before)];
  final a = _tokens(before), b = _tokens(after);
  final hunks = <DiffHunk>[];
  for (final hunk in TokenDiff.diff(a, b)) {
    final last = hunks.lastOrNull;
    // Changed words with only a space between them read as one change.
    if (last != null && a.sublist(last.oldEnd, hunk.oldStart).every((t) => t.trim().isEmpty)) {
      hunks.last = DiffHunk(last.oldStart, hunk.oldEnd, last.newStart, hunk.newEnd);
    } else {
      hunks.add(hunk);
    }
  }
  final out = <ChangePiece>[];
  void add(TextChangeKind kind, List<String> tokens) {
    if (tokens.isNotEmpty) out.add(ChangePiece(kind, tokens.join()));
  }

  var at = 0;
  for (final hunk in hunks) {
    add(TextChangeKind.same, a.sublist(at, hunk.oldStart));
    add(TextChangeKind.removed, a.sublist(hunk.oldStart, hunk.oldEnd));
    add(TextChangeKind.added, b.sublist(hunk.newStart, hunk.newEnd));
    at = hunk.oldEnd;
  }
  add(TextChangeKind.same, a.sublist(at));
  return out;
}

/// The words, spaces and signs of a line as a reader sees them: "9:30", "don't" and "1,000" are one
/// word each; Chinese and Japanese, written without spaces, go letter by letter.
List<String> _tokens(String text) {
  final out = <String>[];
  final tokens = TokenDiff.tokenize(text, DiffGranularity.words);
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (_letterwise.hasMatch(token)) {
      out.addAll(token.runes.map(String.fromCharCode));
      continue;
    }
    if (!_isWord(token)) {
      out.add(token);
      continue;
    }
    final word = StringBuffer(token);
    while (i + 2 < tokens.length && _joins.contains(tokens[i + 1]) && _isWord(tokens[i + 2])) {
      word.write(tokens[i + 1]);
      word.write(tokens[i + 2]);
      i += 2;
    }
    out.add(word.toString());
  }
  return out;
}

const _joins = {':', '.', ',', "'", '’', '-', '/', '@'};
final _letterwise = RegExp(r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]', unicode: true);
final _word = RegExp(r'[\p{Alphabetic}\p{N}]', unicode: true);

bool _isWord(String token) => _word.hasMatch(token);

int _wordCount(String text) => _tokens(text).where(_isWord).length;

({Map<String, int> each, int total}) _countWords(String text) {
  final each = <String, int>{};
  var total = 0;
  for (final token in _tokens(text).where(_isWord)) {
    each[token] = (each[token] ?? 0) + 1;
    total++;
  }
  return (each: each, total: total);
}
