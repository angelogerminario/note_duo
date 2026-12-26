import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

// Typing: pairs, smart backspace, Return, Tab and line prefixes.

void main() {
  group('typing pairs', () {
    for (final (typed, input, expected) in const [
      ('(', 'a ‸', 'a (‸)'),
      ('[', '‸', '[‸]'),
      ('[', '[‸]', '[[‸]]'),
      ('{', '‸', '{‸}'),
      ('"', 'say ‸', 'say "‸"'),
      ('`', '‸', '`‸`'),
      ('`', '`‸`', '``‸'), // type over
      (')', '(a‸)', '(a)‸'),
      (']', '[[x‸]]', '[[x]‸]'),
      // Wrap selections.
      ('*', '«b»', '*«b»*'),
      ('=', '«h»', '=«h»='),
      ('(', '«x»', '(«x»)'),
      (r'$', '«x»', r'$«x»$'),
    ]) {
      test('$typed on $input', () => expect(run(Typed(typed), input), expected));
    }

    for (final (typed, input) in const [
      ('(', '‸abc'), // before a word
      ('"', 'don‸'), // after a letter
      ('`', '``‸'), // building a fence
      ('*', 'a ‸'), // markdown characters only wrap
      (r'$', 'costs ‸'),
      ('ab', '‸'), // more than one character
    ]) {
      test('no pair: $typed on $input', () => expect(run(Typed(typed), input), isNull));
    }

    test('auto-pairing can be turned off', () {
      expect(
        run(const Typed('('), '‸', with_: const EditEngine(settings: EditorSettings(autoPair: false))),
        isNull,
      );
    });

    test('no Markdown wrapping in code', () {
      expect(run(const Typed('*'), '```\n«x»\n```'), isNull);
      expect(run(const Typed('('), '```\n«x»\n```'), '```\n(«x»)\n```');
    });
  });

  group('smart backspace', () {
    for (final (input, expected) in const [
      ('(‸)', '‸'),
      ('[[‸]]', '[‸]'),
      ('"‸"', '‸'),
      ('- ‸', '‸'),
      ('- [ ] ‸task', '‸task'),
      ('\t- ‸x', '\t‸x'),
      ('## ‸Title', '‸Title'),
      ('> ‸q', '‸q'),
      ('> > ‸q', '> ‸q'),
    ]) {
      test(input, () => expect(run(const Backspace(), input), expected));
    }

    test('next to whole blocks and dividers', () {
      // Never join an opening fence onto the line above.
      expect(run(const Backspace(), 'text\n‸```\ncode\n```'), 'text\n‸```\ncode\n```');
      // Text under a block: the caret moves up, nothing joins.
      expect(run(const Backspace(), '```\ncode\n```\n‸after'), '```\ncode\n```‸\nafter');
      expect(run(const Backspace(), '| a |\n| - |\n‸x'), '| a |\n| - |‸\nx');
      expect(run(const Backspace(), '---\na: 1\n---\n‸# H'), '---\na: 1\n---‸\n# H');
      // An empty line under a block goes away.
      expect(run(const Backspace(), '\$\$\nx\n\$\$\n‸\nnext'), '\$\$\nx\n\$\$‸\nnext');
      expect(run(const Backspace(), '```\nc\n```\n‸'), '```\nc\n```‸');
      // Under a divider: the divider goes.
      expect(run(const Backspace(), 'a\n\n---\n‸b'), 'a\n\n‸b');
      // Inside a block, or under ordinary text: the default.
      expect(run(const Backspace(), '```\nx\n‸y\n```'), isNull);
      expect(run(const Backspace(), 'a\n‸b'), isNull);
    });

    test('plain backspace is the default', () {
      expect(run(const Backspace(), 'ab‸'), isNull);
      expect(run(const Backspace(), '‸'), isNull);
      expect(run(const Backspace(), '«ab»'), isNull);
    });
  });

  test('a task box typed with pairing on: the caret goes past the box, the next ] is swallowed', () {
    expect(run(const Typed(' '), '- [‸]'), '- [ ]‸');
    expect(run(const Typed('x'), '\t> 1. [‸]'), '\t> 1. [x]‸');
    expect(run(const Typed(']'), '- [ ]‸'), '- [ ]‸');
    expect(run(const Typed(' '), '- [ ]‸'), isNull);
    expect(run(const Typed(' '), 'a [‸]'), isNull, reason: 'not a list item');
    expect(run(const Typed(' '), '- a [‸]'), isNull, reason: 'not right after the marker');
    expect(run(const Typed(']'), '- [ ]‸ a'), isNull);
    expect(run(const Typed(']'), '[x]‸'), isNull);
  });

  test('the third dash of --- under text gets a blank line above', () {
    expect(run(const Typed('-'), 'Some text\n--‸'), 'Some text\n\n---‸');
    expect(run(const Typed('-'), 'Some text\n\n--‸'), isNull);
    expect(run(const Typed('-'), '--‸'), isNull);
    expect(run(const Typed('-'), '```\ncode\n--‸\n```'), isNull);
    expect(run(const Typed('-'), 'Some text\n--‸ more'), isNull);
  });

  group('edit results', () {
    test('apply back to front', () {
      const r = EditResult([
        TextEdit(SourceRange.at(0), '**'),
        TextEdit(SourceRange.at(1), '**'),
      ], SourceRange.at(0));
      expect(r.applyTo('a'), '**a**');
    });

    test('coalesce into one edit', () {
      const r = EditResult([
        TextEdit(SourceRange.at(2), '**'),
        TextEdit(SourceRange.at(3), '**'),
      ], SourceRange.at(0));
      expect(r.coalesced('a b c'), const TextEdit(SourceRange(2, 3), '**b**'));
    });
  });

  group('Return', () {
    for (final (input, expected) in const [
      // Continue lists.
      ('- a‸', '- a\n- ‸'),
      ('* a‸', '* a\n* ‸'),
      ('+ a‸', '+ a\n+ ‸'),
      ('1. a‸', '1. a\n2. ‸'),
      ('9) a‸', '9) a\n10) ‸'),
      ('- [ ] a‸', '- [ ] a\n- [ ] ‸'),
      ('- [x] done‸', '- [x] done\n- [ ] ‸'),
      ('\t- nested‸', '\t- nested\n\t- ‸'),
      ('  - nested‸', '  - nested\n  - ‸'),
      // Split an item at the caret.
      ('- ab‸cd', '- ab\n- ‸cd'),
      // Renumber the items after.
      ('1. a‸\n2. b\n3. c', '1. a\n2. ‸\n3. b\n4. c'),
      ('1. a‸\n   - sub\n2. b', '1. a\n2. ‸\n   - sub\n3. b'),
      // An empty item ends the list (top level) or outdents (nested).
      ('- a\n- ‸', '- a\n‸'),
      ('- [ ] ‸', '‸'),
      ('1. ‸', '‸'),
      ('- a\n\t- ‸', '- a\n- ‸'),
      // Quotes and callouts.
      ('> q‸', '> q\n> ‸'),
      ('> [!note] Title‸', '> [!note] Title\n> ‸'),
      ('> [!note]\n> body‸', '> [!note]\n> body\n> ‸'),
      ('> q\n> ‸', '> q\n‸'),
      ('> > deep\n> > ‸', '> > deep\n> ‸'),
      ('> - in quote‸', '> - in quote\n> - ‸'),
      // A quote inside a list item: Return goes on inside it; an empty line leaves the quote, not the item.
      ('- a\n  > q‸', '- a\n  > q\n  > ‸'),
      ('- a\n  > q\n  > ‸', '- a\n  > q\n  ‸'),
      // Fences keep indentation; opening an unclosed fence adds the closing one.
      ('```\n  code‸\n```', '```\n  code\n  ‸\n```'),
      ('```swift‸', '```swift\n‸\n```'),
      ('\$\$\nx‸\n\$\$', '\$\$\nx\n‸\n\$\$'),
      ('> ```\n> code‸\n> ```', '> ```\n> code\n> ‸\n> ```'),
      // Plain text, headings, frontmatter, a caret inside the marker: the default.
      ('hello‸', null),
      ('# Heading‸', null),
      ('---\ntags: [a]‸\n---\n', null),
      ('-‸ a', null),
    ]) {
      test(input.replaceAll('\n', r'\n'), () => expect(run(const InsertNewline(), input), expected));
    }

    test('a selection is the default', () => expect(run(const InsertNewline(), '- «a»'), isNull));
  });

  group('Tab and Shift-Tab', () {
    for (final (outdent, input, expected) in const [
      (false, '- a\n- b‸', '- a\n\t- b‸'),
      (true, '- a\n\t- b‸', '- a\n- b‸'),
      (true, '- a\n    - b‸', '- a\n- b‸'),
      (true, '- a\n  - b‸', '- a\n- b‸'),
      (true, '- a‸', null),
      (false, 'plain‸', null),
      // Children move with their parent.
      (false, '- a\n- b‸\n\t- c\n- d', '- a\n\t- b‸\n\t\t- c\n- d'),
      (true, '- a\n\t- b‸\n\t\t- c\n- d', '- a\n- b‸\n\t- c\n- d'),
      // Several selected lines.
      (false, '- a\n«- b\n- c»', '- a\n«\t- b\n\t- c»'),
      // Ordered lists renumber.
      (false, '1. a\n2. b‸\n3. c', '1. a\n\t1. b‸\n2. c'),
      (true, '1. a\n\t1. b‸\n2. c', '1. a\n2. b‸\n3. c'),
      // Tasks and quotes.
      (false, '- [ ] a\n- [ ] b‸', '- [ ] a\n\t- [ ] b‸'),
      (false, '> - a\n> - b‸', '> - a\n> \t- b‸'),
    ]) {
      test(
        '${outdent ? '⇤' : '⇥'} ${input.replaceAll('\n', r'\n')}',
        () => expect(run(outdent ? const Outdent() : const Indent(), input), expected),
      );
    }

    test('custom indent unit', () {
      const spaces = EditEngine(settings: EditorSettings(indentUnit: '  '));
      expect(run(const Indent(), '- a\n- b‸', with_: spaces), '- a\n  - b‸');
      expect(run(const Outdent(), '- a\n    - b‸', with_: spaces), '- a\n  - b‸');
    });
  });

  group('line prefixes', () {
    test('parse', () {
      final p = LinePrefix.parse('\t- [x] done');
      expect(p.indent, '\t');
      expect(p.marker, const ListMarker.bullet('-'));
      expect(p.task, 'x');
      expect(p.content('\t- [x] done'), 'done');

      final q = LinePrefix.parse('> > 3) item');
      expect(q.quoteLevels, 2);
      expect(q.marker, const ListMarker.ordered(3, ')'));

      final h = LinePrefix.parse('### Title');
      expect(h.heading, 3);
      expect(h.content('### Title'), 'Title');

      expect(LinePrefix.parse('**bold**').marker, isNull);
      expect(LinePrefix.parse('#tag').heading, 0);
      expect(LinePrefix.parse('---').marker, isNull);
      expect(LinePrefix.parse('-').marker, const ListMarker.bullet('-'));
      expect(LinePrefix.parse('- [ ]').task, ' ');
      expect(LinePrefix.parse('- [😀] x').task, '😀');
    });

    test('renumber nested lists', () {
      final lines = ['1. a', '1. b', '\t5. x', '\t1. y', '7. c'];
      renumberOrderedLists(lines);
      expect(lines, ['1. a', '2. b', '\t5. x', '\t6. y', '3. c']);
    });
  });

  test('CRLF line endings stay CRLF', () {
    expect(run(const Indent(), '- a\r\n- b‸\r\n- c'), '- a\r\n\t- b‸\r\n- c');
    expect(run(const InsertNewline(), '- a‸\r\n- b'), '- a\n- ‸\r\n- b');
  });
}
