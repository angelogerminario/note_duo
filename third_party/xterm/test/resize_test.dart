// What a resize must keep (Note Duo's patches, CHANGES.md): the text, the cursor on its text, and
// nothing that had been cleared. The panel's handle sends one resize per step of a drag.
import 'dart:math';

import 'package:test/test.dart';
import 'package:xterm/core.dart';

/// The screen's rows, without the spaces at their ends.
List<String> screen(Terminal t) => [
      for (var i = t.buffer.scrollBack; i < t.buffer.height; i++)
        t.buffer.lines[i].getText().trimRight(),
    ];

/// The whole text without its spaces, rows that were one wrapped line joined.
List<String> paragraphs(Terminal t, {int to = 1 << 30}) {
  final out = <String>[];
  for (var i = 0; i < min(t.buffer.height, to); i++) {
    final line = t.buffer.lines[i];
    line.isWrapped && out.isNotEmpty
        ? out.last += line.getText()
        : out.add(line.getText());
  }
  return [for (final text in out) text.replaceAll(' ', '')];
}

void main() {
  for (final (name, text, lines) in [
    ('cleared with its scrollback', '${'old\r\n' * 60}\x1b[H\x1b[2J\x1b[3J', 1000),
    ('its scrollback full', 'old\r\n' * 300, 100),
  ]) {
    test('$name, then resized: what was there stays, nothing comes back', () {
      final t = Terminal(maxLines: lines)..resize(80, 10);
      t.write('${text}one\r\ntwo\r\nprompt> ');
      final before = paragraphs(t);
      for (final (w, h) in [(70, 10), (60, 12), (60, 30), (100, 30), (80, 10)]) {
        t.resize(w, h);
        expect(screen(t), containsAllInOrder(['one', 'two', 'prompt>']));
        expect(t.buffer.currentLine.getText(), 'prompt> ');
        expect(t.buffer.cursorX, 8);
      }
      expect(paragraphs(t).where((l) => l.isNotEmpty), before.where((l) => l.isNotEmpty));
    });
  }

  test('a long line wraps and joins again, the cursor staying under it', () {
    final t = Terminal()..resize(40, 10);
    t.write('${'a' * 60}\r\n${'b' * 35}\r\nprompt> ');
    t.resize(30, 10);
    expect(screen(t).take(5), ['a' * 30, 'a' * 30, 'b' * 30, 'b' * 5, 'prompt>']);
    t.write('X');
    expect(screen(t)[4], 'prompt> X');
    t.resize(60, 10);
    expect(screen(t).take(3), ['a' * 60, 'b' * 35, 'prompt> X']);
  });

  test('a program redrawing from the cursor up draws over its own rows (Claude Code)', () {
    final t = Terminal()..resize(50, 12);
    t.write('${'answer ' * 12}\r\n${'─' * 49}\r\n> \r\n${'─' * 49}\r\n');
    for (final width in [44, 38, 60]) {
      t.resize(width, 12);
      // It goes up to its box's first row, clears from there and draws it anew. The rules it
      // drew wider wrap onto rows of their own first, which it counts.
      final rows = screen(t).indexWhere((l) => l.startsWith('─'));
      t.write('\x1b[${t.buffer.cursorY - rows}A\x1b[J${'─' * (width - 1)}\r\n> \r\n${'─' * (width - 1)}\r\n');
      expect(screen(t).where((l) => l.startsWith('─')), hasLength(2));
      expect(paragraphs(t).first, 'answer' * 12);
    }
  });

  test('cut off text is gone: a line erased while narrow stays empty when wide again', () {
    final t = Terminal()..resize(60, 5);
    t.write('\x1b[?1049h${'x' * 55}\r');
    t.resize(40, 5);
    t.write('\x1b[2K');
    t.resize(60, 5);
    expect(screen(t).first, '');
  });

  test('the saved cursor goes with its text', () {
    final t = Terminal()..resize(40, 10);
    t.write('${'a' * 60}\r\nhere\x1b7\r\nbelow');
    t.resize(20, 10);
    t.write('\x1b8!');
    expect(screen(t), containsAllInOrder(['here!', 'below']));
  });

  test('a selection stays on its text', () {
    final t = Terminal()..resize(40, 10);
    t.write('${'a' * 50}word\r\nprompt> ');
    final at = t.buffer.createAnchor(10, 1);
    t.resize(25, 10);
    expect(t.buffer.lines[at.y].getText(at.x, at.x + 4), 'word');
    t.resize(80, 10);
    expect((at.x, at.y), (50, 0));
  });

  test('any session: every row the screen’s width, the cursor on its text, the text above it kept', () {
    for (var seed = 0; seed < 400; seed++) {
      final r = Random(seed);
      var n = 0;
      final small = r.nextBool();
      final t = Terminal(maxLines: small ? 60 : 5000)..resize(80, 24);
      for (var step = 0; step < 60; step++) {
        switch (r.nextInt(9)) {
          case 0 || 1 || 2:
            // A cell of its own under the cursor shows where it went.
            t.write('\r\x1b[K§${n++}§');
            final cursor = t.buffer.absoluteCursorY;
            final above = paragraphs(t, to: cursor);
            final alt = t.isUsingAltBuffer;
            t.resize(12 + r.nextInt(120), 3 + r.nextInt(50));
            expect(t.buffer.currentLine.getText(), '§${n - 1}§', reason: 'seed $seed step $step');
            if (!alt) {
              final kept = paragraphs(t, to: t.buffer.absoluteCursorY);
              // All of it, or its end when the scrollback is full (its first line may be cut).
              final end = kept.skip(kept.length < above.length || small ? 1 : 0).toList();
              expect(end, above.sublist(above.length - end.length), reason: 'seed $seed step $step');
              if (!small) expect(kept.length, above.length);
            }
          case 3:
            t.write('word ' * r.nextInt(60));
          case 4:
            t.write('漢字👍' * r.nextInt(40));
          case 5:
            t.write('line ${n++}\r\n' * r.nextInt(40));
          case 6:
            t.write('\x1b[${r.nextInt(30)}A\x1b[2K\r${r.nextBool() ? '\x1b[J' : ''}');
          case 7:
            t.write(['\x1b[?1049h', '\x1b[?1049l', '\x1b[H\x1b[2J\x1b[3J'][r.nextInt(3)]);
          case 8:
            t.write('\x1b[${r.nextInt(9)}L\x1b[${r.nextInt(9)}M\x1b[${1 + r.nextInt(9)};${9 + r.nextInt(9)}r\x1b[r');
        }
        expect(t.buffer.height, greaterThanOrEqualTo(t.viewHeight));
        for (var i = 0; i < t.buffer.height; i++) {
          expect(t.buffer.lines[i].length, t.viewWidth);
          expect(t.buffer.lines[i].index, i);
        }
      }
    }
  });
}
