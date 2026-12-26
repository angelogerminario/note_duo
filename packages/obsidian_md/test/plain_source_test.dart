import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// An unlinked mention's range is into the note's plain text; linking it needs the same words
// in the source (`plainRangeInSource`).

/// Where [word]'s [nth] occurrence in [text]'s plain text is in [text], as a string there.
String? sourceOf(String text, String word, {int nth = 0}) {
  final plain = extractMetadata(text).plainText;
  var at = -1;
  for (var i = 0; i <= nth; i++) {
    at = plain.indexOf(word, at + 1);
    if (at < 0) fail('"$word" #$nth is not in the plain text: $plain');
  }
  final range = plainRangeInSource(text, SourceRange(at, at + word.length));
  return range?.of(text);
}

/// Where [word]'s [nth] occurrence in [text]'s plain text is, as a range of [text].
SourceRange? rangeOf(String text, String word, {int nth = 0}) {
  final plain = extractMetadata(text).plainText;
  var at = -1;
  for (var i = 0; i <= nth; i++) {
    at = plain.indexOf(word, at + 1);
  }
  return plainRangeInSource(text, SourceRange(at, at + word.length));
}

void main() {
  test('a word in a paragraph, after frontmatter and other blocks', () {
    const text = '---\ntags: [a]\n---\n# Title\n\nSome **bold** words.\n\nMet Project Alpha today.\n';
    final r = rangeOf(text, 'Project Alpha')!;
    expect(r.of(text), 'Project Alpha');
    expect(r.start, text.indexOf('Project Alpha'));
  });

  test('in a heading, a list, a task, a quote, a callout title and body, a table cell', () {
    const text = '''
# About Project Alpha

- see Project Alpha
- [ ] ask Project Alpha
> quoted Project Alpha
> on two lines Project Alpha

> [!tip] Project Alpha tips
> body Project Alpha

| A | B |
| - | - |
| x | Project Alpha |
''';
    final starts = <int>[];
    for (var i = 0; i < 8; i++) {
      final r = rangeOf(text, 'Project Alpha', nth: i);
      expect(r, isNotNull, reason: 'occurrence $i');
      expect(r!.of(text), 'Project Alpha');
      starts.add(r.start);
    }
    final inSource = [for (final m in 'Project Alpha'.allMatches(text)) m.start];
    expect(starts, inSource, reason: 'each in its place, in order');
  });

  test('the second of two on a line', () {
    const text = 'Alpha and Alpha\n';
    expect(rangeOf(text, 'Alpha', nth: 1)!.start, 10);
  });

  test('none inside a link\'s text, code, math, a tag, or across formatting', () {
    expect(sourceOf('See [[Other|Project Alpha]].\n', 'Project Alpha'), isNull);
    expect(sourceOf('See [Project Alpha](https://x.y).\n', 'Project Alpha'), isNull);
    expect(sourceOf('Run `Project Alpha` now.\n', 'Project Alpha'), isNull);
    expect(
      sourceOf(
        r'Math $Alpha$ here.'
            '\n',
        'Alpha',
      ),
      isNull,
    );
    expect(sourceOf('Tagged #Alpha here.\n', 'Alpha'), isNull);
    expect(sourceOf('A **Project** Alpha.\n', 'Project Alpha'), isNull);
    expect(sourceOf('```\nProject Alpha\n```\n', 'Project Alpha'), isNull);
  });

  test('text split around a lone `*` is one stretch', () {
    const text = 'Project * Alpha\n';
    expect(sourceOf(text, 'Project * Alpha'), 'Project * Alpha');
  });

  test('an escape ends a stretch', () {
    const text =
        r'Project \* Alpha'
        '\n';
    expect(sourceOf(text, 'Project'), 'Project');
    expect(sourceOf(text, 'Project * Alpha'), isNull);
  });

  test('CRLF lines', () {
    const text = '# Title\r\n\r\nMet Project Alpha.\r\n';
    expect(sourceOf(text, 'Project Alpha'), 'Project Alpha');
  });

  test('the fixtures: every word found maps to the same words in the source', () {
    for (final name in ['Welcome.md', 'DuoApp.md', 'EdgeCases.md', 'Ideas.md', 'CRLF.md']) {
      final text = fixture(name);
      final plain = extractMetadata(text).plainText;
      var mapped = 0;
      for (final m in RegExp(r'\w+').allMatches(plain)) {
        final r = plainRangeInSource(text, SourceRange(m.start, m.end));
        if (r == null) continue;
        expect(r.of(text), m[0], reason: '$name at ${m.start}');
        mapped++;
      }
      expect(mapped, greaterThan(0), reason: name);
    }
  });
}
