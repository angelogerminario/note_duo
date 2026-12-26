import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// Every command on random notes and selections: no throw, edits in bounds and apart, the
// selection inside the new text.

const _pieces = [
  '- ',
  '1. ',
  '- [ ] ',
  '> ',
  '> [!note] ',
  '# ',
  '```',
  r'$$',
  '%%',
  '| a | b |\n| - | - |',
  '\n',
  '\n\n',
  '\r\n',
  '\t',
  '  ',
  'text',
  '**b**',
  '[[Link]]',
  '#tag',
  '`c`',
  '😀',
  '---',
  '^id',
  '[^1]: ',
  '<div>',
  '/',
  '[',
  ']',
  '(',
  '*',
  '=',
  '~',
  '"',
];

final _commands = <EditCommand>[
  for (final s in InlineStyle.values) ToggleInline(s),
  const InsertLink(),
  const InsertLink('https://a.b'),
  const InsertNewline(),
  const Indent(),
  const Outdent(),
  const Backspace(),
  const ToggleTask(),
  const CycleTaskStatus(),
  const SetTaskStatus('>'),
  const MoveBlockUp(),
  const MoveBlockDown(),
  const DuplicateBlock(),
  const DeleteBlock(),
  const SelectBlock(),
  const MoveBlock(0, 2),
  const MoveBlock(1, 0),
  for (final t in ['(', '[', '"', '`', '*', '-', 'x']) Typed(t),
  for (final t in const [
    BlockType.paragraph,
    BlockType.heading(2),
    BlockType.bulletList,
    BlockType.numberedList,
    BlockType.taskList,
    BlockType.quote,
    BlockType.callout('tip'),
    BlockType.codeBlock('js'),
    BlockType.mathBlock,
  ])
    TurnInto(t),
];

void main() {
  test('every command on random notes and selections', () {
    var seed = 2026;
    int next() {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed >> 8;
    }

    const engine = EditEngine();
    final texts = [
      fixture('Welcome.md'),
      fixture('EdgeCases.md'),
      fixture('CRLF.md'),
      for (var i = 0; i < 120; i++)
        [for (var j = 0, n = next() % 40; j < n; j++) _pieces[next() % _pieces.length]].join(),
    ];
    var applied = 0;
    for (final text in texts) {
      for (var k = 0; k < 12; k++) {
        final a = next() % (text.length + 1);
        final b = (a + (next().isEven ? 0 : next() % 12)).clamp(0, text.length);
        final sel = SourceRange(a, b);
        for (final command in _commands) {
          final label = '${command.runtimeType} at $sel in ${text.length} units';
          final r = engine.apply(command, text, sel);
          if (r == null) continue;
          applied++;
          final sorted = [...r.edits]..sort((x, y) => x.range.start.compareTo(y.range.start));
          for (var i = 0; i < sorted.length; i++) {
            expect(sorted[i].range.end, lessThanOrEqualTo(text.length), reason: label);
            if (i > 0) {
              expect(
                sorted[i].range.start,
                greaterThanOrEqualTo(sorted[i - 1].range.end),
                reason: '$label: overlapping edits',
              );
            }
          }
          final out = r.applyTo(text);
          expect(r.selection.end, lessThanOrEqualTo(out.length), reason: label);
          splitBlocks(out); // still a note
        }
        engine.autocomplete(text, a);
        engine.blockLink('N', text, sel, makeId: () => 'id');
      }
    }
    expect(applied, greaterThan(1000));
  });
}
