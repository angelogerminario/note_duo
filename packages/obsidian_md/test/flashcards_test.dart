import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

const _deck = '''---
noteduo: flashcards
tags: [spanish]
---

# Greetings

> [!question]- Hello
> Hola

> [!question]+ Good **morning**
> Buenos días
>
> - formal: *buenos días*

> [!info] Not a card: it can't fold.

## Numbers ##

> [!faq]- One
> Uno
> > [!tip]- Nested
> > A nested callout stays in the back.
Plain text ends the card.
> [!question]- Two
> Dos''';

String _apply(String text, TextEdit e) => text.replaceRange(e.range.start, e.range.end, e.replacement);

void main() {
  group('the kind of note', () {
    test('noteduo: flashcards marks a deck, in any case, trimmed', () {
      expect(isFlashcardDeck(_deck), isTrue);
      expect(isFlashcardDeck('---\nNoteDuo:  Flashcards \n---\n'), isTrue);
      expect(noteKindOf('---\nnoteduo: board\n...\nText'), 'board');
    });

    test('no frontmatter, another value or a list is not a deck', () {
      expect(isFlashcardDeck('noteduo: flashcards\n'), isFalse);
      expect(isFlashcardDeck('---\nnoteduo: [flashcards]\n---\n'), isFalse);
      expect(isFlashcardDeck('---\ntitle: x\n---\n'), isFalse);
      expect(isFlashcardDeck('---\nnoteduo: flashcards\n'), isFalse, reason: 'unclosed');
      expect(isFlashcardDeck(''), isFalse);
    });

    test('frontmatterEnd is after the closing line', () {
      expect(frontmatterEnd('---\na: 1\n---\nText'), 13);
      expect(frontmatterEnd('---\r\na: 1\r\n---'), 14);
      expect(frontmatterEnd('Text\n---\n'), isNull);
    });
  });

  group('parseFlashcards', () {
    final cards = parseFlashcards(_deck);

    test('foldable callouts at the top level are cards, with their sections', () {
      expect([for (final c in cards) c.front], ['Hello', 'Good **morning**', 'One', 'Two']);
      expect([for (final c in cards) c.section], ['Greetings', 'Greetings', 'Numbers', 'Numbers']);
      expect([for (final c in cards) '${c.type}${c.fold}'], ['question-', 'question+', 'faq-', 'question-']);
    });

    test('the back is the body without one level of quote markers', () {
      expect(cards[0].back, 'Hola');
      expect(cards[1].back, 'Buenos días\n\n- formal: *buenos días*');
      expect(cards[2].back, 'Uno\n> [!tip]- Nested\n> A nested callout stays in the back.');
      expect(cards[3].back, 'Dos');
    });

    test('a range covers the callout to its last line ending', () {
      expect(cards[0].range.of(_deck), '> [!question]- Hello\n> Hola\n');
      expect(cards[3].range.of(_deck), '> [!question]- Two\n> Dos');
      expect(cards[2].range.of(_deck).endsWith('stays in the back.\n'), isTrue);
    });

    test('the blocks at hand give the same cards', () {
      expect(parseFlashcards(_deck, blocks: splitBlocks(_deck)), cards);
    });

    test('a card without a title or a back', () {
      final c = parseFlashcards('> [!question]-\n').single;
      expect((c.front, c.back), ('', ''));
    });

    test('callouts in a code fence or a list are not cards', () {
      expect(parseFlashcards('```\n> [!question]- No\n> x\n```\n'), isEmpty);
      expect(parseFlashcards('- item\n  > [!question]- No\n'), isEmpty);
    });
  });

  group('edits', () {
    test('flashcardMarkdown quotes each line, the front on one line', () {
      expect(flashcardMarkdown('Hi', 'Hola'), '> [!question]- Hi\n> Hola\n');
      expect(flashcardMarkdown(' Two\nlines ', 'a\n\nb\n\n'), '> [!question]- Two lines\n> a\n>\n> b\n');
      expect(flashcardMarkdown('Q', '  '), '> [!question]- Q\n');
      expect(flashcardMarkdown('', 'x', type: 'faq', fold: '+'), '> [!faq]+\n> x\n');
    });

    test('a card added at the end keeps a blank line above it', () {
      expect(_apply('', addFlashcard('', 'Q', 'A')), '> [!question]- Q\n> A\n');
      expect(_apply('Text', addFlashcard('Text', 'Q', 'A')), 'Text\n\n> [!question]- Q\n> A\n');
      expect(_apply('Text\n', addFlashcard('Text\n', 'Q', 'A')), 'Text\n\n> [!question]- Q\n> A\n');
      expect(_apply('Text\n\n', addFlashcard('Text\n\n', 'Q', 'A')), 'Text\n\n> [!question]- Q\n> A\n');
    });

    test('an added card reads back as it was written', () {
      final text = _apply(_deck, addFlashcard(_deck, 'Three', 'Tres\n\n**tres**'));
      final last = parseFlashcards(text).last;
      expect((last.front, last.back, last.section), ('Three', 'Tres\n\n**tres**', 'Numbers'));
    });

    group('added to a section', () {
      List<String> fronts(String text) => [for (final c in parseFlashcards(text)) '${c.section}: ${c.front}'];

      test('right after its last card, the rest byte for byte', () {
        final edit = addFlashcardTo(_deck, 'Greetings', 'Bye', 'Adiós');
        expect(edit.replacement, '\n> [!question]- Bye\n> Adiós\n');
        final text = _apply(_deck, edit);
        expect(text, contains('*buenos días*\n\n> [!question]- Bye\n> Adiós\n\n> [!info] Not a card'));
        expect(fronts(text)[2], 'Greetings: Bye');
        expect(text.replaceFirst(edit.replacement, ''), _deck);
        expect(fronts(_apply(_deck, addFlashcardTo(_deck, 'Numbers', 'Three', 'Tres'))).last, 'Numbers: Three');
      });

      test('its record line stays with the card above; what is right under it keeps apart', () {
        const deck = '# A\n> [!q]- 1\n> <!--noteduo answers=r-->\n# B\n> [!q]- 2\n';
        expect(
          _apply(deck, addFlashcardTo(deck, 'A', 'new', '')),
          '# A\n> [!q]- 1\n> <!--noteduo answers=r-->\n\n> [!question]- new\n\n# B\n> [!q]- 2\n',
        );
      });

      test('two sections of one name: the one at the place given, else the last', () {
        const deck = '# A\n\n> [!q]- 1\n\n# B\n\n> [!q]- 2\n\n# A\n\n> [!q]- 3\n';
        expect(fronts(_apply(deck, addFlashcardTo(deck, 'A', 'x', '', place: 0))), [
          'A: 1',
          'A: x',
          'B: 2',
          'A: 3',
        ]);
        expect(fronts(_apply(deck, addFlashcardTo(deck, 'A', 'x', '', place: 1))).last, 'A: x');
      });

      test('cards above any heading are a section too', () {
        const deck = '> [!q]- 1\n\n# A\n\n> [!q]- 2\n';
        expect(fronts(_apply(deck, addFlashcardTo(deck, null, 'x', '', place: 0))), ['null: 1', 'null: x', 'A: 2']);
      });

      test("a new one is a heading at the end, as deep as the last card's", () {
        final text = _apply(_deck, addFlashcardTo(_deck, ' Food ', 'Bread', 'Pan'));
        expect(text, '$_deck\n\n## Food\n\n> [!question]- Bread\n> Pan\n');
        final more = _apply(text, addFlashcardTo(text, 'Food', 'Milk', 'Leche'));
        expect(fronts(more).skip(4), ['Food: Bread', 'Food: Milk']);
        expect(_apply('', addFlashcardTo('', 'Food', 'Bread', '')), '# Food\n\n> [!question]- Bread\n');
      });

      test('a heading already there without cards is used, not made twice', () {
        const deck = '# A\n\n> [!q]- 1\n\n# Verbs\n\nTo come.\n\n# C\n\n> [!q]- 3\n';
        final text = _apply(deck, addFlashcardTo(deck, 'Verbs', 'go', 'ir'));
        expect(text, contains('# Verbs\n\nTo come.\n\n> [!question]- go\n> ir\n\n# C\n'));
      });

      test('a deleted card is put back as it was, its record too', () {
        const deck = '# A\n\n> [!faq]+ 1\n> a\n> <!--noteduo answers=r-->\n\n> [!q]- 2\n\n# B\n\n> [!q]- 3\n';
        final card = parseFlashcards(deck).first;
        final less = _apply(deck, deleteFlashcard(deck, card));
        final text = _apply(less, restoreFlashcard(less, card.section, card.range.of(deck)));
        expect(fronts(text), ['A: 2', 'A: 1', 'B: 3']);
        expect(text, contains(card.range.of(deck)));
      });

      test("the note's line endings", () {
        const deck = '# A\r\n\r\n> [!q]- 1\r\n> a\r\n\r\n# B\r\n';
        expect(
          _apply(deck, addFlashcardTo(deck, 'A', 'x', 'y')),
          '# A\r\n\r\n> [!q]- 1\r\n> a\r\n\r\n> [!question]- x\r\n> y\r\n\r\n# B\r\n',
        );
      });
    });

    test('an edited card keeps its type and fold; the rest of the note stays byte for byte', () {
      final card = parseFlashcards(_deck)[2];
      final text = _apply(_deck, editFlashcard(_deck, card, 'Uno?', 'One'));
      expect(text.substring(0, card.range.start), _deck.substring(0, card.range.start));
      expect(text.substring(card.range.start), startsWith('> [!faq]- Uno?\n> One\nPlain text'));
      final last = parseFlashcards(_deck).last;
      expect(
        _apply(_deck, editFlashcard(_deck, last, 'Two', 'Dos!')),
        endsWith('> [!question]- Two\n> Dos!'),
      );
    });

    test('a deleted card takes its blank line along', () {
      const text = '> [!question]- A\n> a\n\n> [!question]- B\n> b\n\n> [!question]- C\n> c';
      final cards = parseFlashcards(text);
      expect(_apply(text, deleteFlashcard(text, cards[0])), '> [!question]- B\n> b\n\n> [!question]- C\n> c');
      expect(_apply(text, deleteFlashcard(text, cards[1])), '> [!question]- A\n> a\n\n> [!question]- C\n> c');
      expect(
        _apply(text, deleteFlashcard(text, cards[2])),
        '> [!question]- A\n> a\n\n> [!question]- B\n> b\n',
      );
      expect(
        _apply(
          '> [!question]- A\n',
          deleteFlashcard('> [!question]- A\n', parseFlashcards('> [!question]- A\n')[0]),
        ),
        '',
      );
    });
  });

  group("a card's record line", () {
    const rec = '<!--noteduo answers=wr at=2026-12-21T01:10:00Z due=2026-12-25T01:10:00Z phase=review-->';
    const text =
        '> [!question]- Hello\n> Hola\n> $rec\n\n'
        '> [!question]- Bye\n> $rec\n'
        '> [!question]- Next\n> Siguiente\n';

    test('its fields are read; it is not part of the back', () {
      final cards = parseFlashcards(text);
      expect(cards.map((c) => c.front), ['Hello', 'Bye', 'Next']);
      expect(cards[0].back, 'Hola');
      expect(cards[0].record, {
        'answers': 'wr',
        'at': '2026-12-21T01:10:00Z',
        'due': '2026-12-25T01:10:00Z',
        'phase': 'review',
      });
      expect(cards[0].recordRange!.of(text), '> $rec\n');
      expect(cards[1].back, '', reason: 'a card without an answer, its record right under it');
      expect(cards[2].record, isEmpty, reason: 'a card right after a record line is a card of its own');
      expect(cards[2].recordRange, isNull);
    });

    test('a comment in a nested quote, or another comment, is the back', () {
      const t = '> [!question]- Q\n> > <!--noteduo answers=r-->\n> <!-- answers=r -->\n';
      final card = parseFlashcards(t).single;
      expect(card.record, isEmpty);
      expect(card.back, '> <!--noteduo answers=r-->\n<!-- answers=r -->');
    });

    test('fields: key=value words; odd words skipped; written back the same', () {
      expect(parseRecordFields('a=1  b= c=x=y junk =z'), {'a': '1', 'b': '', 'c': 'x=y'});
      expect(recordLineOf({'answers': 'wr', 'odd': 'a b--c'}), '> <!--noteduo answers=wr odd=ab-c-->');
      final again = parseFlashcards(
        '> [!question]- Q\n${recordLineOf({'answers': 'wr', 'odd': 'a b--c'})}\n',
      );
      expect(again.single.record, {'answers': 'wr', 'odd': 'ab-c'});
    });

    test("a record set: in place, or as the card's last line; the rest stays byte for byte", () {
      final cards = parseFlashcards(text);
      final changed = _apply(text, setFlashcardRecord(text, cards[0], {'answers': 'wrr'}));
      expect(changed, text.replaceFirst('> $rec\n', '> <!--noteduo answers=wrr-->\n'));
      final added = _apply(text, setFlashcardRecord(text, cards[2], {'answers': 'a'}));
      expect(added, '$text> <!--noteduo answers=a-->\n');
      expect(parseFlashcards(added).map((c) => c.back), ['Hola', '', 'Siguiente']);
      const bare = '> [!question]- Q\n> A';
      expect(
        _apply(bare, setFlashcardRecord(bare, parseFlashcards(bare).single, {'answers': 'r'})),
        '$bare\n> <!--noteduo answers=r-->',
      );
      const crlf = '> [!question]- Q\r\n> A\r\n';
      expect(
        _apply(crlf, setFlashcardRecord(crlf, parseFlashcards(crlf).single, {'answers': 'r'})),
        '$crlf> <!--noteduo answers=r-->\r\n',
      );
      expect(parseFlashcards('$crlf> <!--noteduo answers=r-->\r\n').single.record, {'answers': 'r'});
    });

    test('edited, a card keeps its record; deleted, it goes with it; forgotten, all go', () {
      final cards = parseFlashcards(text);
      final edited = _apply(text, editFlashcard(text, cards[0], 'Hi', 'Hola!'));
      expect(parseFlashcards(edited)[0].record, cards[0].record);
      expect(parseFlashcards(edited)[0].back, 'Hola!');
      expect(_apply(text, deleteFlashcard(text, cards[0])), startsWith('> [!question]- Bye\n'));
      final forgotten = _apply(text, forgetFlashcardRecords(text, cards)!);
      expect(forgotten, text.replaceAll('> $rec\n', ''));
      expect(parseFlashcards(forgotten).every((c) => c.record.isEmpty), isTrue);
      expect(forgetFlashcardRecords(forgotten, parseFlashcards(forgotten)), isNull);
    });
  });
}
