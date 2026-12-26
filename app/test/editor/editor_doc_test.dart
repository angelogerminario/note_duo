import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/motion.dart';
import 'package:note_duo/editor/model/text_sel.dart';

const note = '# Title\n\nSome **bold** text\n- item one\n- [ ] task\n> quote\n\n```dart\ncode\n```\nend\n';

/// The editor invariant: the text is the concatenation of the block sources, in order, with
/// each block's start where the previous ended.
void expectInvariant(EditorDoc doc) {
  expect(doc.blocks.map((b) => b.block.source).join(), doc.text);
  var at = 0;
  for (final b in doc.blocks) {
    expect(b.start, at);
    at = b.end;
  }
  expect(doc.blocks.map((b) => b.id).toSet(), hasLength(doc.blocks.length), reason: 'ids are unique');
}

void main() {
  group('blocks', () {
    test('the text is the concatenation of block sources, byte for byte', () {
      for (final text in [
        note,
        '',
        'no newline at the end',
        'crlf\r\nlines\r\n\r\n- a\r\n',
        'emoji 😀 and é\n\n😀😀\n',
        '﻿bom stays text\n',
        '---\ntitle: x\n---\nbody\n',
      ]) {
        final doc = EditorDoc(text);
        expect(doc.text, text);
        expectInvariant(doc);
      }
    });

    test('untouched blocks keep their ids and sources across edits elsewhere', () {
      final doc = EditorDoc(note);
      final before = [for (final b in doc.blocks) (b.id, b.block.source)];
      final at = note.indexOf('item one') + 'item'.length;
      final edited = doc.blockIndexAt(at);
      doc.replace(at, at, ' first');
      expectInvariant(doc);
      expect(doc.text, note.replaceFirst('item one', 'item first one'));
      expect(doc.blocks, hasLength(before.length));
      for (var i = 0; i < before.length; i++) {
        expect(doc.blocks[i].id, before[i].$1, reason: 'block $i keeps its id');
        if (i != edited) expect(doc.blocks[i].block.source, before[i].$2, reason: 'block $i is untouched');
      }
      expect(doc.blocks[edited].fieldText, 'item first one');
    });

    test('splitting a block gives the new block a new id; joining keeps the first', () {
      final doc = EditorDoc('one two\nthree\n');
      final first = doc.blocks.first.id;
      final ids = doc.blocks.map((b) => b.id).toSet();
      doc.replace(3, 4, '\n');
      expect(doc.text, 'one\ntwo\nthree\n');
      expect(doc.blocks.first.id, first);
      expect(doc.blocks, hasLength(ids.length + 1));
      expect(doc.blocks.where((b) => !ids.contains(b.id)), hasLength(1), reason: 'one new id');
      doc.replace(3, 4, ' ');
      expect(doc.blocks.first.id, first);
      expectInvariant(doc);
    });

    test('blockIndexAt: a line ending belongs to its line, the next offset to the next', () {
      final doc = EditorDoc('ab\ncd\n');
      expect(doc.blockAt(2).fieldText, 'ab');
      expect(doc.blockAt(3).fieldText, 'cd');
      expect(doc.blockAt(6).fieldText, '', reason: 'the end of the note');
    });

    test('content ranges: list and task prefixes are outside, heading hashes inside', () {
      final doc = EditorDoc(note);
      final item = doc.blockAt(note.indexOf('item'));
      expect(item.fieldText, 'item one');
      expect(item.contentStart, note.indexOf('item'));
      final task = doc.blockAt(note.indexOf('task'));
      expect(task.fieldText, 'task');
      final heading = doc.blocks.first;
      expect(heading.fieldText, '# Title');
      expect(doc.blockAt(note.indexOf('quote')).fieldText, 'quote');
    });
  });

  group('selection', () {
    test('clamp moves out of a prefix to the content start', () {
      final doc = EditorDoc(note);
      expect(doc.clamp(note.indexOf('- item')), note.indexOf('item one'));
      expect(doc.clamp(note.indexOf('- [ ]') + 3), note.indexOf('task'));
      expect(doc.clamp(-5), 0);
      expect(doc.clamp(note.length + 9), note.length);
    });

    test('a range may end at a line start (a selected block keeps its marker); a caret may not', () {
      final doc = EditorDoc(note);
      final item = note.indexOf('- item');
      expect(doc.normalize(TextSel(item, item + 4)), TextSel(item, item + 4));
      expect(doc.normalize(TextSel(item + 1, item + 4)), TextSel(item + 2, item + 4));
      expect(doc.normalize(TextSel.collapsed(item)), TextSel.collapsed(item + 2));
    });

    test('a CRLF line ending is atomic', () {
      final doc = EditorDoc('ab\r\ncd\r\n');
      expect(doc.clamp(3), 2, reason: 'between \\r and \\n: back to the line end');
      expect(doc.lineEnding, '\r\n');
      expect(EditorDoc('ab\ncd').lineEnding, '\n');
    });

    test('replace puts the caret after the insert unless told otherwise', () {
      final doc = EditorDoc('hello\n');
      final change = doc.replace(5, 5, ' world');
      expect(doc.selection, const TextSel.collapsed(11));
      expect(change.removed, '');
      expect(change.inserted, ' world');
      expect(change.after, doc.selection);
      doc.replace(0, 5, 'HELLO', selection: const TextSel(0, 5));
      expect(doc.selection, const TextSel(0, 5));
      expect(doc.revision, 2);
    });
  });

  group('adopt (the file changed elsewhere)', () {
    test('one replacement of what differs: other blocks keep ids, the caret maps', () {
      final doc = EditorDoc(note);
      final ids = doc.blocks.map((b) => b.id).toList();
      final caret = note.indexOf('end');
      doc.select(TextSel.collapsed(caret));
      final next = note.replaceFirst('Some', 'Some more');
      final change = doc.adopt(next)!;
      expect(doc.text, next);
      expect(change.removed, '');
      expect(change.inserted, 'more ', reason: 'the shortest difference');
      expect(doc.blocks.map((b) => b.id).toList(), ids);
      expect(doc.selection, TextSel.collapsed(caret + 5));
      expectInvariant(doc);
    });

    test('nothing differs: no change', () {
      expect(EditorDoc(note).adopt(note), isNull);
    });

    test('never splits a surrogate pair or a CRLF', () {
      final doc = EditorDoc('a😀b\r\nc\r\n');
      final change = doc.adopt('a😃b\r\nc\r\n')!;
      expect(change.removed, '😀');
      expect(change.inserted, '😃');
      final crlf = EditorDoc('a\r\nb\n');
      final c = crlf.adopt('a\nb\n')!;
      expect(crlf.text, 'a\nb\n');
      expect(c.removed.contains('\r'), isTrue);
      expectInvariant(crlf);
    });

    test('a caret inside the changed range goes to its end', () {
      final doc = EditorDoc('one two three\n');
      doc.select(const TextSel.collapsed(5));
      doc.adopt('one 2 three\n');
      expect(doc.selection, const TextSel.collapsed(5));
      final other = EditorDoc('one two three\n')..select(const TextSel.collapsed(13));
      other.adopt('one three\n');
      expect(other.selection, const TextSel.collapsed(9), reason: 'after the change: moved back');
      final inside = EditorDoc('one two three\n')..select(const TextSel.collapsed(6));
      inside.adopt('one three\n');
      expect(inside.selection, const TextSel.collapsed(5), reason: 'inside: to the change’s end');
    });
  });

  group('motion', () {
    test('charStep never splits a surrogate pair and skips prefixes', () {
      final doc = EditorDoc('a😀b\n- c\n');
      expect(charStep(doc, 1, true), 3);
      expect(charStep(doc, 3, false), 1);
      expect(charStep(doc, 4, true), doc.blocks[1].contentStart, reason: 'past the bullet');
      expect(charStep(doc, doc.blocks[1].contentStart, false), 4);
    });

    test('charStep takes a whole emoji, flag or accented letter', () {
      for (final one in ['👨‍👩‍👧', '👍🏽', '🇮🇹', 'e\u0301']) {
        final doc = EditorDoc('a${one}b');
        expect(charStep(doc, 1, true), 1 + one.length, reason: one);
        expect(charStep(doc, 1 + one.length, false), 1, reason: one);
      }
    });

    test('a word keeps its accents and its apostrophe; paragraphs in code are its lines', () {
      final doc = EditorDoc("don't cafe\u0301 x");
      expect(wordStep(doc, 0, true), 5);
      expect(wordAt(doc, 2), const TextSel(0, 5));
      expect(wordAt(doc, 8), const TextSel(6, 11));
      final code = EditorDoc('```\none\ntwo\n```\nafter');
      final two = code.text.indexOf('two');
      expect(paragraphAt(code, two + 1), TextSel(two, two + 3));
      expect(paragraphStep(EditorDoc('one two\nthree'), 2, true), 7);
      expect(paragraphStep(EditorDoc('one two\nthree'), 7, true), 13);
    });

    test('wordStep and wordAt', () {
      final doc = EditorDoc('hello, wide world\nnext\n');
      expect(wordStep(doc, 0, true), 5);
      expect(wordStep(doc, 5, true), 11);
      expect(wordStep(doc, 17, false), 12);
      expect(wordAt(doc, 8), const TextSel(7, 11));
      expect(wordAt(doc, 5), const TextSel(0, 5));
    });
  });
}
