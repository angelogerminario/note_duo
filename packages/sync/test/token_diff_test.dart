import 'dart:math';

import 'package:sync/sync.dart';
import 'package:test/test.dart';

List<String> words(String text) => TokenDiff.tokenize(text, DiffGranularity.words);
List<String> lines(String text) => TokenDiff.tokenize(text, DiffGranularity.lines);

/// [old] with [hunks] applied (taking the replacements from [new]).
List<String> applyHunks(List<String> old, List<String> after, List<DiffHunk> hunks) {
  final out = <String>[];
  var cursor = 0;
  for (final h in hunks) {
    out
      ..addAll(old.sublist(cursor, h.oldStart))
      ..addAll(after.sublist(h.newStart, h.newEnd));
    cursor = h.oldEnd;
  }
  return out..addAll(old.sublist(cursor));
}

int lcs(List<String> a, List<String> b) {
  final t = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = a[i] == b[j] ? t[i + 1][j + 1] + 1 : max(t[i + 1][j], t[i][j + 1]);
    }
  }
  return t[0][0];
}

void main() {
  group('tokenize', () {
    test('round trips', () {
      const text = "Hello, world! It's 2026-11-11.\n\n- [ ] task\r\nlast";
      for (final g in DiffGranularity.values) {
        expect(TokenDiff.tokenize(text, g).join(), text);
      }
      expect(lines('a\nb\n'), ['a\n', 'b\n']);
    });

    test('words: runs of letters, digits and _, runs of blanks, single others', () {
      expect(words('snake_case2 \t x.y!!'), ['snake_case2', ' \t ', 'x', '.', 'y', '!', '!']);
      expect(words('città 2026'), ['città', ' ', '2026']);
      expect(words('日本語のテキスト'), ['日本語のテキスト']);
      expect(words('½ ²'), ['½', ' ', '²']);
      expect(words('a\n\nb'), ['a', '\n', '\n', 'b']);
    });

    test('a CRLF is one token, in words and in lines', () {
      expect(words('a\r\nb'), ['a', '\r\n', 'b']);
      expect(lines('a\r\nb\rc\nd'), ['a\r\n', 'b\r', 'c\n', 'd']);
      expect(lines('\r\n\r\n'), ['\r\n', '\r\n']);
    });

    test('lines end at every Unicode line break', () {
      expect(lines('a b c\u0085d\x0Be\x0Cf'), ['a ', 'b ', 'c\u0085', 'd\x0B', 'e\x0C', 'f']);
    });

    test('words never split a grapheme cluster', () {
      // A decomposed é stays inside its word; combining marks after a space stay with it.
      expect(words('café ok'), ['café', ' ', 'ok']);
      expect(words('a ́b'), ['a', ' ́', 'b']);
      // Emoji: one token per cluster (ZWJ family, flag, skin tone), surrogates never split.
      expect(words('👨‍👩‍👧🇮🇹👍🏽x'), ['👨‍👩‍👧', '🇮🇹', '👍🏽', 'x']);
      expect(words('🎉🎉'), ['🎉', '🎉']);
    });

    test('empty text has no tokens', () {
      expect(words(''), isEmpty);
      expect(lines(''), isEmpty);
    });
  });

  group('diff', () {
    test('finds hunks', () {
      final (before: a, after: b, :hunks) =
          TokenDiff.diffTexts('the quick brown fox', 'the slow brown dog', DiffGranularity.words);
      expect(hunks, hasLength(2));
      expect(a.sublist(hunks[0].oldStart, hunks[0].oldEnd).join(), 'quick');
      expect(b.sublist(hunks[0].newStart, hunks[0].newEnd).join(), 'slow');
      expect(b.sublist(hunks[1].newStart, hunks[1].newEnd).join(), 'dog');
    });

    test('equal inputs give no hunks; one side empty gives one', () {
      expect(TokenDiff.diff(['a', 'b'], ['a', 'b']), isEmpty);
      expect(TokenDiff.diff([], ['a']), [const DiffHunk(0, 0, 0, 1)]);
      expect(TokenDiff.diff(['a', 'b', 'c'], ['a', 'c']), [const DiffHunk(1, 2, 1, 1)]);
    });

    test('hunks are minimal and rebuild the new tokens (random)', () {
      final random = Random(7);
      for (var run = 0; run < 2000; run++) {
        List<String> gen() => List.generate(random.nextInt(10), (_) => 'abc'[random.nextInt(3)]);
        final a = gen(), b = gen();
        final hunks = TokenDiff.diff(a, b);
        expect(applyHunks(a, b, hunks), b, reason: '$a → $b');
        final edited = hunks.fold(0, (n, h) => n + (h.oldEnd - h.oldStart) + (h.newEnd - h.newStart));
        expect(edited, a.length + b.length - 2 * lcs(a, b), reason: '$a → $b: $hunks');
        for (var i = 1; i < hunks.length; i++) {
          // Hunks are separated by at least one matched token.
          expect(hunks[i].oldStart, greaterThan(hunks[i - 1].oldEnd));
          expect(hunks[i].newStart, greaterThan(hunks[i - 1].newEnd));
        }
      }
    });

    test('past maxEditSteps it gives one hunk for the changed middle', () {
      final a = ['head', for (var i = 0; i < 1000; i++) 'a$i', 'tail'];
      final b = ['head', for (var i = 0; i < 1000; i++) 'b$i', 'tail'];
      expect(TokenDiff.diff(a, b), [const DiffHunk(1, 1001, 1, 1001)]);
    });
  });
}
