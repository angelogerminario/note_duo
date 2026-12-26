// Decks of flashcards (internal 1313): a note marked `noteduo: flashcards` opens on its cards as a
// list, not its text; cards are foldable callouts, added, edited and deleted as edits of the note;
// Study shows them one at a time, answered Wrong, Almost or Right, each answer kept in the card's
// record line (internal 1381); the answers covered in the list until a tap (internal 1382), which
// also brings Edit and Delete; the counts choose what Study takes; the mode menu shows the text; a
// deck has its own icon; a phone's deck menu (Shuffle, Answer First) is its ⋯, Study the page's
// (internal 1371), and a round goes back to the deck with ‹ or a swipe from the left edge
// (internal 1384). Studying itself: study_test.dart; adding cards: card_sheet_test.dart.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../shell/support.dart';
import 'support.dart';

const _deck = '''---
noteduo: flashcards
---

Intro text stays in the note.

# Greetings

> [!question]- Hello
> Hola

> [!question]- Good morning
> Buenos días
''';

Future<String> _file(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));

String? _open(WidgetTester tester, String path) => sessionOf(tester).documents.openText(VaultPath(path));

Future<void> _openDeck(WidgetTester tester, {Map<String, String> more = const {}}) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'Spanish.md': _deck, ...more}),
    alphaOpen(),
    size: const Size(1200, 800),
  );
  tabsOf(tester).open(note('Spanish.md'));
  await tester.pumpAndSettle();
}

Future<void> _cardMenu(WidgetTester tester, int index, String item) async {
  await tester.longPress(find.byKey(ValueKey('deck-card-$index')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(item)));
  await tester.pumpAndSettle();
}

Finder _hidden(int index) => find.descendant(
  of: find.byKey(ValueKey('deck-card-$index')),
  matching: find.byKey(const Key('deck-hidden-answer')),
);

/// Taps a card on its question (its buttons, once open, are lower).
Future<void> _tapCard(WidgetTester tester, int index) async {
  await tester.tapAt(tester.getTopLeft(find.byKey(ValueKey('deck-card-$index'))) + const Offset(30, 24));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a deck opens on its cards as a list, its answers hidden until a tap', (tester) async {
    await _openDeck(tester);
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    expect(find.byType(NoteEditor), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('deck-count'))).data, '2 cards in Greetings');
    expect(find.byKey(const Key('deck-standing-fresh')), findsNothing, reason: 'nothing answered yet');
    expect(
      find.descendant(of: find.byKey(const Key('deck-page')), matching: find.text('Greetings  2')),
      findsOneWidget,
      reason: "the cards' section (the outline has it too)",
    );
    expect(find.textContaining('Hello'), findsOneWidget);
    expect(_hidden(0), findsOneWidget, reason: 'not seen before studying');
    expect(_hidden(1), findsOneWidget);
    expect(find.byKey(const Key('deck-card-edit')), findsNothing);

    final answer = tester.getTopLeft(find.textContaining('Hola'));
    await _tapCard(tester, 0);
    expect(_hidden(0), findsNothing, reason: 'a tap shows it');
    expect(_hidden(1), findsOneWidget);
    expect(tester.getTopLeft(find.textContaining('Hola')), answer, reason: 'where it was, covered');
    expect(find.byKey(const Key('deck-card-edit')), findsOneWidget);
    await _tapCard(tester, 0);
    expect(_hidden(0), findsOneWidget, reason: 'and hides it again');
    expect(find.byKey(const Key('deck-card-edit')), findsNothing);

    await tapKey(tester, 'deck-hide-answers');
    expect(find.byKey(const Key('deck-hidden-answer')), findsNothing, reason: 'the eye shows them all');
    await _tapCard(tester, 0);
    expect(find.byKey(const Key('card-sheet')), findsNothing, reason: 'a tap opens the card all the same');
    await tapKey(tester, 'deck-card-edit');
    expect(find.text('Edit Card'), findsOneWidget);
    await tapKey(tester, 'card-close');
    expect(find.byKey(const Key('card-sheet')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a long question and a long answer wrap in the list, not cut at one line', (tester) async {
    final question = List.filled(12, 'What is it').join(' ');
    await openDeck(
      tester,
      size: const Size(400, 860),
      deck:
          '---\nnoteduo: flashcards\n---\n\n> [!question]- Hi\n> Hola\n\n> [!question]- $question?\n> Hola\n',
    );
    double height(String text) => tester.getSize(find.textContaining(text)).height;
    expect(height(question), greaterThan(height('Hi') * 2.5));
    await closeApp(tester);
  });

  testWidgets('the counts stay in place and choose what Study takes; a second tap gives it back', (
    tester,
  ) async {
    final now = DateTime.now();
    await openWith(tester, {
      'Hello': (answers: 'w', due: now.subtract(const Duration(days: 1))),
      'Good morning': (answers: 'r', due: now.add(const Duration(days: 9))),
    });
    final kinds = ['fresh', 'review', 'weak', 'all'];
    expect([for (final k in kinds) countOf(tester, k)], ['1', '1', '1', '3']);
    expect(studyWords(tester), 'Study 2 Cards', reason: 'what is due and the new one');
    final places = [for (final k in kinds) tester.getRect(find.byKey(Key('deck-pick-$k')))];
    final study = tester.getRect(find.byKey(const Key('deck-study-button')));
    for (final (kind, words) in [
      ('fresh', 'Study 1 New Card'),
      ('review', 'Study 1 to Review'),
      ('weak', 'Study 1 Weak Card'),
      ('all', 'Study All 3 Cards'),
    ]) {
      await tapKey(tester, 'deck-pick-$kind');
      expect(studyWords(tester), words);
      expect([for (final k in kinds) tester.getRect(find.byKey(Key('deck-pick-$k')))], places);
      expect(tester.getRect(find.byKey(const Key('deck-study-button'))), study);
    }
    await tapKey(tester, 'deck-pick-all');
    expect(studyWords(tester), 'Study 2 Cards');
    await tapKey(tester, 'deck-pick-fresh');
    await tapKey(tester, 'deck-study-button');
    expect(showing('Bread'), isTrue);
    expect(textOf(tester, 'study-count'), '1 left');
    await closeApp(tester);
  });

  testWidgets('a round takes the notice of a deleted card away, off its buttons', (tester) async {
    await _openDeck(tester);
    await _tapCard(tester, 0);
    await tapKey(tester, 'deck-card-delete');
    expect(find.byKey(const Key('deck-card-deleted')), findsOneWidget);
    await tapKey(tester, 'deck-study-button');
    expect(find.byKey(const Key('deck-card-deleted')), findsNothing);
    expect(find.byKey(const Key('study-show')).hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('cards are edited and deleted as edits of the note; a deleted one comes back', (tester) async {
    await _openDeck(tester);
    await _cardMenu(tester, 1, 'card-edit');
    expect(find.text('Edit Card'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('card-back')), 'Buenos días (until noon)');
    await tester.tap(find.byKey(const Key('card-save')));
    await tester.pumpAndSettle();
    expect(
      _open(tester, 'Spanish.md'),
      endsWith('> [!question]- Good morning\n> Buenos días (until noon)\n'),
    );
    final whole = _open(tester, 'Spanish.md')!;
    await _tapCard(tester, 0);
    await tapKey(tester, 'deck-card-delete');
    expect(_open(tester, 'Spanish.md'), isNot(contains('Hello')));
    expect(find.byKey(const Key('deck-card-edit')), findsNothing, reason: 'the next card is not open');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_open(tester, 'Spanish.md'), whole);

    // Something written since: back at its section's end, nothing else touched.
    await _tapCard(tester, 0);
    await tapKey(tester, 'deck-card-delete');
    final document = sessionOf(tester).documents.documents.whereType<NoteDocument>().single;
    document.apply(
      DocEdit(document.doc.text.length, document.doc.text.length, '\nMore.\n', TextSel.collapsed(0)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    final back = _open(tester, 'Spanish.md')!;
    expect(back.indexOf('- Hello'), greaterThan(back.indexOf('- Good morning')));
    expect(back, contains('More.'));

    await _cardMenu(tester, 1, 'card-delete');
    final text = _open(tester, 'Spanish.md')!;
    expect(text, isNot(contains('Hello')));
    expect(
      text,
      startsWith('---\nnoteduo: flashcards\n---\n\nIntro text stays in the note.\n\n# Greetings\n\n> [!q'),
    );
    expect(tester.widget<Text>(find.byKey(const Key('deck-count'))).data, '1 card in Greetings');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(await _file(tester, 'Spanish.md'), text, reason: 'saved');
    await closeApp(tester);
  });

  testWidgets("the mode menu shows a deck's text, and its cards again", (tester) async {
    await _openDeck(tester);
    await tester.tap(find.byKey(const Key('note-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('note-mode-livePreview')));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditor), findsOneWidget);
    expect(find.byKey(const Key('deck-page')), findsNothing);

    await tester.tap(find.byKey(const Key('note-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-mode-cards')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a note that becomes a deck while its text is edited keeps its text', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plain.md': 'Words.\n'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    tabsOf(tester).open(note('Plain.md'));
    await tester.pumpAndSettle();
    final document = tester.state<NoteEditorState>(find.byType(NoteEditor)).widget.document;
    document.apply(DocEdit(0, 0, '---\nnoteduo: flashcards\n---\n', TextSel.collapsed(0)));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditor), findsOneWidget);
    expect(find.byKey(const Key('deck-page')), findsNothing);
    await tester.tap(find.byKey(const Key('note-mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-mode-cards')), findsOneWidget, reason: 'its cards are a pick away');
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets("New Flashcards makes a marked note and opens its cards; a deck's tab has its icon", (
    tester,
  ) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plain.md': 'Words.\n'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    await tester.tap(find.byKey(const Key('files-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-new-flashcards')));
    await tester.pumpAndSettle();
    expect(await _file(tester, 'Flashcards.md'), '---\nnoteduo: flashcards\n---\n\n');
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    expect(find.text('No cards yet'), findsOneWidget);
    expect(find.byKey(const Key('deck-study-button')), findsNothing, reason: 'nothing to study');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.flashcards), findsWidgets, reason: 'the tab, once indexed');
    await closeApp(tester);
  });

  testWidgets("on a phone Study is the page's and the deck's menu its ⋯ (internal 1371)", (tester) async {
    final many = StringBuffer(_deck);
    for (var i = 0; i < 12; i++) {
      many.write('\n> [!question]- Word $i\n> Palabra $i\n');
    }
    await pumpNoteDuo(tester, await hostWith({'Spanish.md': '$many'}), alphaOpen());
    tabsOf(tester).open(note('Spanish.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page-toolbar')), findsNothing);
    expect(find.byKey(const Key('deck-menu')), findsNothing, reason: "the phone's ⋯ has it");
    final study = find.byKey(const Key('deck-study-button'));
    expectOnScreen(tester, study);
    expectHittable(tester, study);

    await tester.tap(find.byKey(const Key('phone-more')));
    await tester.pumpAndSettle();
    for (final item in ['deck-shuffle', 'deck-answer-first']) {
      expect(find.byKey(Key(item)), findsOneWidget, reason: item);
    }
    expect(find.byKey(const Key('note-mode-cards')), findsOneWidget, reason: 'the deck as text, a pick away');
    await tester.tapAt(const Offset(4, 400)); // closes it
    await tester.pumpAndSettle();

    // The last card scrolls into view.
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byKey(const Key('deck-page')), matching: find.byType(Scrollable)),
    );
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expectOnScreen(tester, find.byKey(const ValueKey('deck-card-13')));
    expectHittable(tester, find.byKey(const Key('deck-add-to-0')));
    expectHittable(tester, find.byKey(const Key('deck-new-section')));
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();

    await tester.tap(study);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('study-view')), findsOneWidget);
    expect(find.byKey(const Key('study-close')), findsNothing, reason: "the phone's ‹ goes back");
    expectClear(tester, find.byKey(const Key('study-count')), find.byKey(const Key('phone-buttons')));
    expectOnScreen(tester, find.byKey(const Key('study-count')));
    await tester.tap(find.byKey(const Key('study-show')));
    await tester.pumpAndSettle();
    for (final answer in ['wrong', 'almost', 'right']) {
      expectHittable(tester, find.byKey(Key('study-$answer')));
    }

    // From the left edge: the deck under the finger, then the deck; the note stays open.
    final swipe = await tester.startGesture(const Offset(4, 400));
    await swipe.moveBy(const Offset(20, 0));
    await swipe.moveBy(const Offset(150, 0));
    await tester.pump();
    expect(find.byKey(const Key('deck-page')), findsOneWidget, reason: 'the deck shows under the round');
    expect(find.byKey(const Key('study-view')), findsOneWidget);
    await swipe.moveBy(const Offset(150, 0));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('study-view')), findsNothing);
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    expect(pageTitle(tester), 'Spanish');

    // ‹ the same, from a deck scrolled: it comes back at its top, the bar's title gone with it.
    final title = find.byKey(const Key('phone-title')).hitTestable();
    tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const Key('deck-page')), matching: find.byType(Scrollable)).first,
        )
        .position
        .jumpTo(60);
    await tester.pumpAndSettle();
    expect(title, findsOneWidget, reason: 'the large name scrolled away');
    await tester.tap(study);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('study-view')), findsNothing);
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    expect(title, findsNothing, reason: 'the name shows large again');
    // Then ‹ leaves the deck.
    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deck-page')), findsNothing);
    await closeApp(tester);
  });
}
