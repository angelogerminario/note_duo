// Studying a deck (internal 1313–1324, 1371): one Study takes the cards spaced repetition says are due
// (then new ones), or those of the count tapped above it (New, To Review, Weak, All); three answers, Wrong,
// Almost and Right, each saying when the card comes back, or a swipe of the turned card, which flips over
// to its answer (internal 1383); a Wrong card comes back in the round, Almost and Right are done for it;
// every answer goes to the card's record line in the note (internal 1381), which the deck shows and Forget
// My Answers takes out; records left in `.noteduo/flashcards.json` move into the cards; the deck's menu
// keeps Shuffle and Answer First; a card is as large as its room lets it, the same on both sides, on the
// pile of those to come. Going back to the last card, keys and the end's list: study_back_test.dart.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show MenuAction;
import 'package:note_duo/flashcards/study_card.dart';
import 'package:note_duo/flashcards/study_marks.dart';

import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../shell/support.dart';
import 'support.dart';

void main() {
  testWidgets('Study: new cards in order; Wrong comes back in the round, Almost and Right are done', (
    tester,
  ) async {
    await openDeck(tester);
    expect(studyWords(tester), 'Study 3 New Cards');
    expect(
      [
        for (final k in ['fresh', 'review', 'weak', 'all']) countOf(tester, k),
      ],
      ['3', '0', '0', '3'],
    );
    await tapKey(tester, 'deck-study-button');
    expect(find.byKey(const Key('study-view')), findsOneWidget);
    expect(textOf(tester, 'study-count'), '3 left');
    expect(textOf(tester, 'study-last'), 'New card');
    expect(showing('Hello'), isTrue);
    expect(find.byKey(const Key('study-wrong')), findsNothing, reason: 'the answer first');
    expect(showing('Hola'), isFalse);

    await tester.tap(find.byKey(const Key('study-show')));
    await tester.pump(StudyCard.flip * 0.3);
    expect(showing('Hola'), isFalse, reason: 'the card flips over: the question side still up');
    await tester.pumpAndSettle();
    expect(showing('Hola'), isTrue, reason: 'its answer side');
    expect(showing('Hello'), isTrue, reason: 'the question small above it');
    expect(textOf(tester, 'study-when-wrong'), 'again soon');
    final right = textOf(tester, 'study-when-right');
    expect(right, matches(RegExp(r'^(tomorrow|in \d+ days)$')), reason: 'a new card known: days');
    await tapKey(tester, 'study-wrong'); // Hello comes back after Good morning and Bread
    expect(showing('Good morning'), isTrue);
    await tapKey(tester, 'study-card'); // a tap on the card turns it too
    await tapKey(tester, 'study-almost'); // done for the round
    expect(textOf(tester, 'study-count'), '2 left');
    expect(showing('Bread'), isTrue);
    await tapKey(tester, 'study-show');
    final bread = textOf(tester, 'study-when-right');
    await tapKey(tester, 'study-right');
    expect(showing('Hello'), isTrue, reason: 'back after two others');
    expect(textOf(tester, 'study-last'), 'Missed last time');
    await answerCard(tester, 'right');

    expect(find.byKey(const Key('study-done')), findsOneWidget);
    expect(textOf(tester, 'study-score'), '1 of 3 right');
    expect(textOf(tester, 'study-count'), 'Done');
    String result(int row) => [
      for (final text
          in find
              .descendant(of: find.byKey(Key('study-result-$row')), matching: find.byType(RichText))
              .evaluate())
        (text.widget as RichText).text.toPlainText(),
    ].join(' ');
    expect(
      result(0),
      allOf(contains('Hello'), contains('Wrong')),
      reason: 'its first answer; the weakest on top',
    );
    expect(result(1), allOf(contains('Good morning'), contains('Almost')));
    expect(result(2), allOf(contains('Bread'), contains('Right')));
    expect(find.text('Practice the 2 on Top'), findsOneWidget);

    final records = await recordsOf(tester);
    expect(answersOf(records, 'Hello'), 'wr');
    expect(answersOf(records, 'Good morning'), 'a');
    expect(answersOf(records, 'Bread'), 'r');
    final due = DateTime.parse(records['Bread']!['due']!);
    expect(dueWhen(due, DateTime.now()), bread, reason: 'it comes back when the button said');
    expect(await sessionOf(tester).vault.readMetadata('flashcards'), isNull, reason: 'the note has them');
    expect(deckDocument(tester).history.canUndo, isFalse);

    await tapKey(tester, 'study-missed');
    expect(showing('Hello') || showing('Good morning'), isTrue);
    expect(textOf(tester, 'study-count'), '2 left');
    await tapKey(tester, 'study-close');
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    expect(standingBar('1 known, 2 shaky'), findsOneWidget);
    final parts = find.descendant(
      of: find.byKey(const Key('deck-standing-bar')),
      matching: find.byType(DecoratedBox),
    );
    expect(parts, findsNWidgets(2), reason: 'shaky and known');
    for (final part in parts.evaluate()) {
      expect(tester.getSize(find.byWidget(part.widget)).isEmpty, isFalse, reason: 'the bar shows');
    }
    await closeApp(tester);
  });

  testWidgets('a swipe of the turned card answers: right Right, left Wrong; a short one springs back', (
    tester,
  ) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-study-button');
    final card = find.byKey(const Key('study-card'));
    await tester.drag(card, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'study-count'), '3 left', reason: 'not turned: nothing answered');
    expect(showing('Hello'), isTrue);

    await tapKey(tester, 'study-show');
    await tester.timedDrag(card, const Offset(40, 0), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(showing('Hello'), isTrue, reason: 'a short, slow swipe springs back');
    await tester.drag(card, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(showing('Good morning'), isTrue);
    await tapKey(tester, 'study-show');
    await tester.drag(card, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(showing('Bread'), isTrue);
    await tapKey(tester, 'study-show');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight); // → is Right too
    await tester.pumpAndSettle();
    expect(showing('Good morning'), isTrue, reason: 'missed: back in the round');
    final records = await recordsOf(tester);
    expect(
      [answersOf(records, 'Hello'), answersOf(records, 'Good morning'), answersOf(records, 'Bread')],
      ['r', 'w', 'r'],
    );
    await closeApp(tester);
  });

  testWidgets('Study takes the due cards; then the deck is caught up, says when, and goes through all', (
    tester,
  ) async {
    final now = DateTime.now();
    final later = now.add(const Duration(days: 9)), overdue = now.subtract(const Duration(days: 2));
    await openWith(tester, {
      'Hello': (answers: 'r', due: later),
      'Good morning': (answers: 'r', due: overdue),
      'Bread': (answers: 'r', due: later),
    });
    expect(studyWords(tester), 'Study 1 to Review');
    expect(countOf(tester, 'review'), '1');
    await tapKey(tester, 'deck-study-button');
    expect(showing('Good morning'), isTrue);
    expect(textOf(tester, 'study-last'), 'Right last time');
    await answerCard(tester, 'right');
    expect(textOf(tester, 'study-next-due'), startsWith('Done for today. Next card due'));
    await tapKey(tester, 'study-back');

    expect(textOf(tester, 'deck-caught-up'), startsWith('Next card due'));
    expect(countOf(tester, 'weak'), '0', reason: 'every card known');
    expect(studyWords(tester), 'Study All 3 Cards');
    await tapKey(tester, 'deck-study-button');
    expect(showing('Hello'), isTrue, reason: "the deck's order");
    expect(textOf(tester, 'study-count'), '3 left');
    await closeApp(tester);
  });

  testWidgets('Weak: the missed and shaky ones, weakest first; a missed one comes back', (tester) async {
    await openWith(tester, {
      'Hello': (answers: 'aa', due: null),
      'Good morning': (answers: 'rrr', due: null),
      'Bread': (answers: 'www', due: null),
    });
    expect(countOf(tester, 'weak'), '2');
    await tapKey(tester, 'deck-pick-weak');
    expect(studyWords(tester), 'Study 2 Weak Cards');
    await tapKey(tester, 'deck-study-button');
    expect(textOf(tester, 'study-count'), '2 left');
    String front() => ['Hello', 'Good morning', 'Bread'].firstWhere(showing);
    final shown = [front()];
    await answerCard(tester, 'wrong');
    while (find.byKey(const Key('study-done')).evaluate().isEmpty) {
      shown.add(front());
      await answerCard(tester, 'right');
      expect(shown.length, lessThan(8));
    }
    expect(shown.toSet(), {'Hello', 'Bread'}, reason: 'the known card stays out');
    expect(shown.where((f) => f == shown.first), hasLength(2), reason: 'missed: back once: $shown');
    expect(find.text('Practice the One on Top'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets("the deck's menu keeps Shuffle and Answer First; Forget My Answers forgets the deck", (
    tester,
  ) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-menu');
    expect(find.byKey(const Key('deck-forget')), findsNothing, reason: 'nothing to forget yet');
    await tapKey(tester, 'deck-answer-first');
    await tapKey(tester, 'deck-study-button');
    expect(find.text('Show Question'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('study-asked')), matching: find.textContaining('Hola')),
      findsOneWidget,
      reason: 'the answer up',
    );
    await tapKey(tester, 'study-show');
    await tapKey(tester, 'study-wrong');
    await tapKey(tester, 'study-close');

    await deckMenuItem(tester, 'deck-shuffle');
    await tapKey(tester, 'deck-menu');
    for (final key in ['deck-shuffle', 'deck-answer-first']) {
      expect(tester.widget<MenuAction>(find.byKey(Key(key))).checked, isTrue, reason: key);
    }
    expect(await recordsOf(tester), isNotEmpty);
    await tapKey(tester, 'deck-forget');
    await tapKey(tester, 'deck-forget-confirm');
    expect(find.byKey(const Key('deck-standing-bar')), findsNothing);
    expect(await recordsOf(tester), isEmpty, reason: 'the record lines are gone');
    expect(deckDocument(tester).undo(), isTrue);
    await tester.pumpAndSettle();
    expect(
      standingBar('1 missed, 2 new'),
      findsOneWidget,
      reason: 'Forget is an edit: undone, they are back',
    );
    await closeApp(tester);
  });

  testWidgets('a record stays with its card when its front is edited', (tester) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-study-button');
    await answerCard(tester, 'wrong'); // Hello
    await tapKey(tester, 'study-close');

    await tester.longPress(find.byKey(const ValueKey('deck-card-0')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'card-edit');
    await tester.enterText(find.byKey(const Key('card-front')), 'Hi');
    await tester.pump();
    await tapKey(tester, 'card-save');
    final records = await recordsOf(tester);
    expect(answersOf(records, 'Hi'), 'w');
    expect(records.containsKey('Hello'), isFalse);
    expect(standingBar('1 missed, 2 new'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('records left in .noteduo/flashcards.json move into the cards; the file goes', (tester) async {
    final later = DateTime.now().add(const Duration(days: 9));
    final old = jsonEncode({
      'version': 1,
      'decks': {
        'Spanish.md': {
          'Hello': oldRecord((answers: 'wr', due: later)),
          'Bread': oldRecord((answers: 'w', due: null)),
        },
      },
    });
    await openWith(tester, {'Bread': (answers: 'rr', due: later)}, more: {'.noteduo/flashcards.json': old});
    final records = await recordsOf(tester);
    expect(answersOf(records, 'Hello'), 'wr');
    expect(DateTime.parse(records['Hello']!['due']!).difference(later).inSeconds.abs(), lessThan(2));
    expect(answersOf(records, 'Bread'), 'rr', reason: "a card's own record wins over the old file's");
    expect(records.containsKey('Good morning'), isFalse);
    expect(await sessionOf(tester).vault.readMetadata('flashcards'), isNull, reason: 'none left in it');
    expect(studyWords(tester), 'Study 1 New Card', reason: 'Good morning');
    await closeApp(tester);
  });

  testWidgets('old records stay in their file while the deck’s note can’t take them', (tester) async {
    final old = jsonEncode({
      'version': 1,
      'decks': {
        'Spanish.md': {'Hello': oldRecord((answers: 'wr', due: null))},
      },
    });
    final host = await hostWith({'Spanish.md': spanish, '.noteduo/flashcards.json': old});
    host.refuses = (path) => path == 'Spanish.md';
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Spanish.md'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(await sessionOf(tester).vault.readMetadata('flashcards'), isNotNull);
    host.refuses = (_) => false;
    await sessionOf(tester).saveAll();
    expect(answersOf(await recordsOf(tester), 'Hello'), 'wr');
    await closeApp(tester);
  });

  testWidgets('a card uses its room, the same on both sides, clear of the edges; a long one scrolls in it', (
    tester,
  ) async {
    final long = List.filled(80, 'A long answer that goes on.').join(' ');
    await openDeck(
      tester,
      size: const Size(400, 860),
      deck: '---\nnoteduo: flashcards\n---\n\n> [!question]- Hi\n> Hola\n\n> [!question]- Long\n> $long\n',
    );
    await tapKey(tester, 'deck-study-button');
    final room = tester.getRect(find.byKey(const Key('study-view')));
    final small = tester.getRect(find.byKey(const Key('study-card')));
    expect(small.height, greaterThan(room.height * 0.5), reason: 'the free room is used');
    expect(small.left, greaterThan(8), reason: 'the edges stay clear');
    expect(small.right, lessThan(400 - 8));
    double pile(int n) => tester.widget<AnimatedOpacity>(find.byKey(Key('study-pile-$n'))).opacity;
    expect([pile(1) > 0, pile(2) > 0], [true, false], reason: 'one card to come behind it');
    expectOnScreen(tester, find.byKey(const Key('study-show')));
    await tapKey(tester, 'study-show');
    expect(tester.getSize(find.byKey(const Key('study-card'))), small.size, reason: 'flipped, the same card');
    await tapKey(tester, 'study-right');
    expect(tester.getRect(find.byKey(const Key('study-card'))), small, reason: 'as large with the pile gone');
    await tapKey(tester, 'study-show');
    final big = tester.getRect(find.byKey(const Key('study-card')));
    expect(big, small, reason: 'a long answer scrolls inside it');
    expect([pile(1), pile(2)], [0, 0], reason: 'the last card: no pile left');
    expect(big.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const Key('study-wrong'))).top));
    for (final answer in ['wrong', 'almost', 'right']) {
      expectHittable(tester, find.byKey(Key('study-$answer')));
    }
    await closeApp(tester);
  });
}
