import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

// The block commands: tasks, turn into, block operations.

void main() {
  group('tasks', () {
    for (final (input, expected) in const [
      ('- [ ] a‸', '- [x] a‸'),
      ('- [x] a‸', '- [ ] a‸'),
      ('- [/] a‸', '- [x] a‸'),
      ('- a‸', '- [ ] a‸'),
      ('plain‸', '- [ ] plain‸'),
      ('# Head‸', '- [ ] Head‸'),
      ('> quoted‸', '> - [ ] quoted‸'),
      ('«- [ ] a\n- [ ] b»', '«- [x] a\n- [x] b»'),
      ('\t- [ ] nested‸', '\t- [x] nested‸'),
      ('- [😀] odd‸', '- [x] odd‸'),
    ]) {
      test('toggle ${input.replaceAll('\n', r'\n')}', () => expect(run(const ToggleTask(), input), expected));
    }

    test('cycle', () {
      expect(run(const CycleTaskStatus(), '- [ ] a‸'), '- [/] a‸');
      expect(run(const CycleTaskStatus(), '- [/] a‸'), '- [x] a‸');
      expect(run(const CycleTaskStatus(), '- [x] a‸'), '- [-] a‸');
      expect(run(const CycleTaskStatus(), '- [-] a‸'), '- [ ] a‸');
      expect(run(const CycleTaskStatus(), '- [?] a‸'), '- [ ] a‸');
      expect(run(const CycleTaskStatus(), '- a‸'), isNull);
    });

    test('set a state', () {
      expect(run(const SetTaskStatus('>'), '- [ ] a‸'), '- [>] a‸');
      expect(run(const SetTaskStatus('?'), '- a‸'), '- [?] a‸');
      expect(run(const SetTaskStatus(' '), '- [ ] a‸'), isNull);
    });
  });

  group('turn into', () {
    for (final (type, input, expected) in const [
      (BlockType.heading(1), 'Title‸', '# Title‸'),
      (BlockType.heading(2), '# Title‸', '## Title‸'),
      (BlockType.heading(2), '## Title‸', 'Title‸'),
      (BlockType.paragraph, '### T‸', 'T‸'),
      (BlockType.bulletList, 'a‸', '- a‸'),
      (BlockType.bulletList, '- a‸', 'a‸'),
      (BlockType.numberedList, '«a\nb»', '«1. a\n2. b»'),
      (BlockType.numberedList, '- a‸', '1. a‸'),
      (BlockType.taskList, '- a‸', '- [ ] a‸'),
      (BlockType.taskList, '1. a‸', '- [ ] a‸'),
      (BlockType.bulletList, '- [x] a‸', '- a‸'),
      (BlockType.heading(1), '- item‸', '# item‸'),
      (BlockType.bulletList, '> quoted‸', '> - quoted‸'),
      (BlockType.quote, 'a‸', '> a‸'),
      (BlockType.quote, '«a\n\nb»', '«> a\n>\n> b»'),
      (BlockType.quote, '> a‸', 'a‸'),
      (BlockType.quote, '> [!tip] T\n> body‸', 'T\nbody‸'),
      (BlockType.callout('note'), 'a‸', '> [!note]\n> a‸'),
      (BlockType.callout('tip'), '> [!note]\n> a‸', '> [!tip]\n> a‸'),
      (BlockType.callout('note'), '> [!note]\n> a‸', 'a‸'),
      (BlockType.callout('info'), '> quoted‸', '> [!info]\n> quoted‸'),
      (BlockType.codeBlock('swift'), 'let x = 1‸', '```swift\nlet x = 1‸\n```'),
      (BlockType.codeBlock('js'), '```swift\nx‸\n```', '```js\nx‸\n```'),
      (BlockType.codeBlock('swift'), '```swift\nx‸\n```', 'x‸'),
      (BlockType.mathBlock, 'x^2‸', '\$\$\nx^2‸\n\$\$'),
      (BlockType.mathBlock, '\$\$\nx‸\n\$\$', 'x‸'),
      (BlockType.mathBlock, '```\nx‸\n```', '\$\$\nx‸\n\$\$'),
      (BlockType.paragraph, '```\nline‸\n```', 'line‸'),
      (BlockType.heading(1), '```\nline‸\n```', '# line‸'),
      (BlockType.quote, '```\nline‸\n```', '> line‸'),
      (BlockType.quote, '> [!note]‸', '‸'),
    ]) {
      test('$type ${input.replaceAll('\n', r'\n')}', () => expect(run(TurnInto(type), input), expected));
    }
  });

  group('block operations', () {
    test('move top-level blocks', () {
      expect(run(const MoveBlockUp(), 'A\n\nB‸'), 'B‸\n\nA');
      expect(run(const MoveBlockDown(), 'A‸\n\nB'), 'B\n\nA‸');
      expect(run(const MoveBlockUp(), 'A‸\n\nB'), isNull);
      expect(run(const MoveBlockDown(), 'A\n\nB‸'), isNull);
      expect(run(const MoveBlockUp(), '# H\n\npa‸ra'), 'pa‸ra\n\n# H');
    });

    test('move list items with their children', () {
      expect(run(const MoveBlockUp(), '- a\n- b‸'), '- b‸\n- a');
      expect(run(const MoveBlockDown(), '- a‸\n\t- child\n- b'), '- b\n- a‸\n\t- child');
      expect(run(const MoveBlockUp(), '- a\n\t- x\n\t- y‸'), '- a\n\t- y‸\n\t- x');
      // A one-item list moves as a block.
      expect(run(const MoveBlockUp(), 'P\n\n- only‸'), '- only‸\n\nP');
      // The first item of a longer list can't move up.
      expect(run(const MoveBlockUp(), 'P\n\n- a‸\n- b'), isNull);
      // Items in a callout.
      expect(run(const MoveBlockUp(), '> [!todo]\n> - a\n> - b‸'), '> [!todo]\n> - b‸\n> - a');
    });

    test('a quote inside an item moves with it; from the quote, the item moves', () {
      expect(run(const MoveBlockDown(), '- a‸\n  > q\n- b'), '- b\n- a‸\n  > q');
      expect(run(const MoveBlockDown(), '- a\n  > q‸\n- b'), '- b\n- a\n  > q‸');
    });

    test('an item is a child when indented to its parent’s text column, a sibling when less', () {
      expect(run(const MoveBlockDown(), '- a‸\n - b\n- c'), ' - b\n- a‸\n- c');
      expect(run(const MoveBlockDown(), '- a‸\n  - b\n- c'), '- c\n- a‸\n  - b');
      expect(
        run(const MoveBlockDown(), '-   a‸\n  - b\n-   c'),
        '  - b\n-   a‸\n-   c',
        reason: 'its text at 4',
      );
    });

    test('never above frontmatter', () {
      expect(run(const MoveBlockUp(), '---\na: 1\n---\nB‸'), isNull);
    });

    test('duplicate', () {
      expect(run(const DuplicateBlock(), 'A‸\n\nB'), 'A\n\nA‸\n\nB');
      expect(run(const DuplicateBlock(), '- a‸\n- b'), '- a\n- a‸\n- b');
    });

    test('delete', () {
      expect(run(const DeleteBlock(), 'A‸\n\nB'), '‸B');
      expect(run(const DeleteBlock(), 'A\n\nB‸'), 'A‸');
      expect(run(const DeleteBlock(), '- a\n- b‸\n- c'), '- a\n‸- c');
      expect(run(const DeleteBlock(), '- a\n- b‸'), '- a‸');
      expect(run(const DeleteBlock(), 'only‸'), '‸');
    });

    test('select', () {
      expect(run(const SelectBlock(), 'A\n\nmy pa‸ra\nline 2\n\nC'), 'A\n\n«my para\nline 2»\n\nC');
      expect(run(const SelectBlock(), '- a\n- b‸'), '- a\n«- b»');
      expect(run(const SelectBlock(), '> [!note]\n> a‸\n> b\n\nx'), '«> [!note]\n> a\n> b»\n\nx');
      expect(run(const SelectBlock(), 'a\n‸\nb'), isNull);
    });

    test('drag to reorder', () {
      const text = 'A\n\nB\n\nC';
      String? drag(int from, int to) =>
          engine.apply(MoveBlock(from, to), text, const SourceRange.at(0))?.applyTo(text);
      expect(drag(0, 2), 'B\n\nA\n\nC');
      expect(drag(0, 3), 'B\n\nC\n\nA');
      expect(drag(2, 0), 'C\n\nA\n\nB');
      expect(drag(1, 0), 'B\n\nA\n\nC');
      expect(drag(1, 1), isNull);
      expect(drag(1, 2), isNull);
      expect(drag(5, 0), isNull);
    });

    test('drag skips frontmatter', () {
      const text = '---\na: 1\n---\nA\n\nB';
      expect(EditEngine.movableBlocks(text), hasLength(2));
      expect(
        engine.apply(const MoveBlock(1, 0), text, const SourceRange.at(0))?.applyTo(text),
        '---\na: 1\n---\nB\n\nA',
      );
    });

    test('a list is one movable block; a change of bullet starts another', () {
      expect(EditEngine.movableBlocks('- a\n\t- b\n\n- c\nlazy\n* d').map((r) => r.length), [18, 3]);
    });

    test('links to blocks', () {
      (BlockLink?, String) link(String marked) {
        final (text, sel) = parseMarked(marked);
        final r = engine.blockLink('Note', text, sel, makeId: () => 'abc123');
        return (r, r?.edit?.applyTo(text) ?? text);
      }

      var (r, text) = link('para‸');
      expect(r?.link, '[[Note#^abc123]]');
      expect(text, 'para ^abc123');

      (r, text) = link('para ^old‸');
      expect(r?.link, '[[Note#^old]]');
      expect(r?.edit, isNull);

      (r, text) = link('- item‸\n- two');
      expect(text, '- item ^abc123\n- two');

      (r, _) = link('## My Head ##‸');
      expect(r?.link, '[[Note#My Head]]');
      expect(r?.edit, isNull);

      (r, text) = link('| a |\n| - |\n| 1‸ |');
      expect(text, '| a |\n| - |\n| 1 |\n\n^abc123');

      (r, _) = link('| a |\n| - |\n| 1‸ |\n\n^tbl');
      expect(r?.blockId, 'tbl');
    });

    test('random block ids look right', () {
      final id = randomBlockId();
      expect(id, matches(RegExp(r'^[a-z0-9]{6}$')));
    });
  });
}
