import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// Fixtures, fuzz and pathological inputs keep every invariant and stay bounded.

const _pieces = [
  '*',
  '_',
  '~',
  '~~',
  '=',
  '==',
  '`',
  '``',
  r'$',
  r'$$',
  '%',
  '%%',
  '[',
  ']',
  '(',
  ')',
  '!',
  '#',
  '^',
  '|',
  r'\',
  '<',
  '>',
  '-',
  '+',
  '1.',
  ' ',
  '  ',
  '\n',
  '\n\n',
  '\t',
  '\r\n',
  '\r',
  'a',
  'b',
  '😀',
  '[[',
  ']]',
  '> ',
  '- [ ] ',
  '```',
  '---',
  'http://x.y',
  '<kbd>',
  'é',
  '[!note]',
  '    ',
  '| a | b |\n| - | - |',
  '^id',
  '[^1]',
  '[^1]: ',
  '#tag',
  ':',
  '"',
  "'",
  '{',
  '}',
  '<div>',
  '📅 2026-01-01',
  '\u{D800}',
];

final pathological = <String>[
  '${'>' * 500} deep',
  '*' * 5000,
  '[' * 3000,
  '[[' * 1000,
  '${'`' * 1000} x',
  r'$' * 1000,
  '**a ' * 2000,
  '${'*a ' * 300}b${' c*' * 300}',
  [for (var i = 0; i < 200; i++) '${'  ' * i}- x'].join('\n'),
  [for (var i = 0; i < 200; i++) '${'> ' * i}- x'].join('\n'),
  String.fromCharCodes([0xD800, 0x41, 0xDC00, 0x23, 0xD83D]),
  '',
  '\n\n\n',
  '\r\r\r',
  // Deepest block nesting combined with deepest inline nesting.
  [
    for (var i = 0; i < 40; i++) '${'> ' * (i ~/ 2)}${'  ' * i}- ',
    '${'[' * 40}x${'](u)' * 40} ${'^[' * 40}${']' * 40} ${'**a ' * 60}${' b**' * 60}',
  ].join('\n'),
  '${'```\n' * 300}x',
  '${'| a ' * 500}|\n${'| - ' * 500}|',
  '${'%%' * 1000}\n${'%%\n' * 500}',
  '${'#' * 3000} ${'#a' * 1000}',
  '---\n${'k: v\n' * 2000}---',
];

void main() {
  for (final name in ['Welcome.md', 'DuoApp.md', 'Ideas.md', 'EdgeCases.md', 'CRLF.md']) {
    test('fixture $name keeps every invariant', () => checkNote(fixture(name), name));
  }

  test('fuzz: random syntax soup never throws and keeps invariants', () {
    var seed = 0x9E3779B9;
    int next() {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed >> 8;
    }

    for (var i = 0; i < 600; i++) {
      final count = next() % 160;
      final text = [for (var j = 0; j < count; j++) _pieces[next() % _pieces.length]].join();
      checkNote(text, 'fuzz #$i');
    }
  });

  test('random edits of a real note keep invariants', () {
    var seed = 42;
    int next() {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed >> 8;
    }

    var text = fixture('Welcome.md');
    for (var n = 0; n < 400; n++) {
      final at = next() % (text.length + 1);
      if (next().isEven && text.isNotEmpty) {
        final end = (at + next() % 8).clamp(0, text.length);
        text = text.replaceRange(at, end, '');
      } else {
        text = text.replaceRange(at, at, _pieces[next() % _pieces.length]);
      }
      checkNote(text, 'edit #$n');
    }
  });

  for (var i = 0; i < pathological.length; i++) {
    test('pathological input #$i stays bounded', () {
      final watch = Stopwatch()..start();
      checkNote(pathological[i], 'pathological #$i');
      // JIT and the invariant checks included; the parser itself takes a few ms on these.
      expect(watch.elapsedMilliseconds, lessThan(3000));
    });
  }

  test('2,000-line note: split, inlines and metadata stay fast', () {
    final body = fixture('Welcome.md').split('\n').skip(6).toList(); // no frontmatter
    final lines = <String>[];
    while (lines.length < 2000) {
      lines.addAll(body);
    }
    final text = lines.take(2000).join('\n');
    extractMetadata(text); // warm up
    final watch = Stopwatch()..start();
    for (var n = 0; n < 5; n++) {
      extractMetadata(text);
    }
    // JIT numbers; AOT on the Mac: benchmark/split_benchmark.dart has the targets.
    expect(watch.elapsedMicroseconds / 5, lessThan(200000));
  });
}
