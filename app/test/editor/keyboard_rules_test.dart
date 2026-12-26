import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:obsidian_md/obsidian_md.dart';

const engine = EditEngine();

/// [marked] with `‸` for the caret (`«…»` for a selection) as a document.
EditorDoc docOf(String marked) {
  final caret = marked.indexOf('‸');
  if (caret >= 0) return EditorDoc(marked.replaceFirst('‸', ''))..select(TextSel.collapsed(caret));
  final open = marked.indexOf('«'), close = marked.indexOf('»') - 1;
  return EditorDoc(marked.replaceFirst('«', '').replaceFirst('»', ''))..select(TextSel(open, close));
}

/// The document after [edit], marked like the input.
String marked(EditorDoc doc, DocEdit edit) {
  doc.replace(edit.from, edit.to, edit.insert, selection: edit.selection);
  final s = doc.selection;
  final t = doc.text;
  return s.isCollapsed
      ? t.replaceRange(s.head, s.head, '‸')
      : t.replaceRange(s.end, s.end, '»').replaceRange(s.start, s.start, '«');
}

/// Types [insert] at the selection as the keyboard would.
String type(String input, String insert, {bool composing = false}) {
  final doc = docOf(input);
  final s = doc.selection;
  final edit = keyboardEdit(
    doc,
    engine,
    s.start,
    s.end,
    insert,
    TextSel.collapsed(s.start + insert.length),
    composing: composing,
  );
  return marked(doc, edit);
}

/// One Backspace at the caret, as the keyboard sends it: it deletes the character before
/// (two units for a surrogate pair, one for the `\n` of a CRLF).
String backspace(String input) {
  final doc = docOf(input);
  final at = doc.selection.head;
  final low = doc.text.codeUnitAt(at - 1);
  final from = at - (low >= 0xDC00 && low <= 0xDFFF ? 2 : 1);
  final edit = keyboardEdit(doc, engine, from, at, '', TextSel.collapsed(from), composing: false);
  return marked(doc, edit);
}

void main() {
  group('Return', () {
    for (final (input, expected) in const [
      ('plain‸', 'plain\n‸'),
      ('- a‸', '- a\n- ‸'),
      ('- [ ] a‸', '- [ ] a\n- [ ] ‸'),
      ('1. a‸\n2. b', '1. a\n2. ‸\n3. b'),
      ('- a\n- ‸', '- a\n‸'),
      ('> q‸', '> q\n> ‸'),
      ('## Head‸line', '## Head\n‸line'),
      ('## ‸Head', '## \n‸Head'),
    ]) {
      test(input.replaceAll('\n', r'\n'), () => expect(type(input, '\n'), expected));
    }

    test('a CRLF note gets CRLF from the engine and from a plain Return', () {
      expect(type('- a‸\r\n- b', '\n'), '- a\r\n- ‸\r\n- b');
      expect(type('a‸\r\nb', '\n'), 'a\r\n‸\r\nb');
    });

    test('Return over a selection replaces it', () {
      expect(type('a«bc»d', '\n'), 'a\n‸d');
    });
  });

  group('Backspace', () {
    for (final (input, expected) in const [
      ('ab‸', 'a‸'),
      ('- ‸item', '‸item'),
      ('- [ ] ‸task', '‸task'),
      ('> ‸q', '‸q'),
      ('## ‸Title', '‸Title'),
      ('a\n‸b', 'a‸b'),
      ('text\n‸```\ncode\n```', 'text\n‸```\ncode\n```'),
      ('a😀‸', 'a‸'),
    ]) {
      test(input.replaceAll('\n', r'\n'), () => expect(backspace(input), expected));
    }

    test('deleting a CRLF deletes both units', () {
      expect(backspace('a\r\n‸b'), 'a‸b');
    });
  });

  group('typing', () {
    test('auto-pairs brackets', () => expect(type('a ‸', '('), 'a (‸)'));
    test('wraps a selection', () => expect(type('«b»', '*'), '*«b»*'));
    test('plain text goes in as typed', () => expect(type('ab‸', 'c'), 'abc‸'));
    test('while composing, nothing is rewritten', () {
      expect(type('a ‸', '(', composing: true), 'a (‸');
    });
    test('more than one character is pasted as is', () => expect(type('‸', '(x'), '(x‸'));
  });

  group('commands', () {
    test('a command that applies is one edit; one that doesn’t is null', () {
      final doc = docOf('- [ ] task‸');
      final edit = commandEdit(doc, engine, const ToggleTask())!;
      expect(marked(doc, edit), '- [x] task‸');
      expect(commandEdit(docOf('plain‸'), engine, const Outdent()), isNull);
    });

    test('a noop edit only moves the caret', () {
      const edit = DocEdit(3, 3, '', TextSel.collapsed(1));
      expect(edit.isNoop, isTrue);
    });
  });
}
