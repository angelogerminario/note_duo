// Going back to the last card while studying (the arrow by the bar, ⌘Z): its new answer takes the
// place of the old one in its record, once, also after the round's last card and after leaving the
// round; the keys on the buttons, only where there is a keyboard; the end's list of a long round.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show KeyCap;

import '../shell/support.dart';
import 'support.dart';

final _undo = find.byKey(const Key('study-undo'));

void main() {
  testWidgets('back to the last card: answered anew, its record has only the new answer', (tester) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-study-button');
    expect(_undo, findsNothing, reason: 'nothing answered yet');
    await answerCard(tester, 'wrong'); // Hello
    expect(showing('Good morning'), isTrue);
    expect(answersOf(await recordsOf(tester), 'Hello'), 'w');

    await tapKey(tester, 'study-undo');
    expect(showing('Hello'), isTrue);
    expect(showing('Hola'), isTrue, reason: 'turned: its answers are there');
    expect(textOf(tester, 'study-count'), '3 left');
    expect(_undo, findsNothing, reason: 'one step back');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'w', reason: 'it stands until answered anew');
    final when = textOf(tester, 'study-when-right');
    await tapKey(tester, 'study-right');
    final record = (await recordsOf(tester))['Hello']!;
    expect(record['answers'], 'r', reason: 'the new answer in place of the old');
    expect(record['phase'], isNotNull);
    expect(when, isNot('again soon'));
    expect(textOf(tester, 'study-count'), '2 left', reason: 'Right: done for the round');

    // Once more, by key.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(showing('Hello'), isTrue);
    await tapKey(tester, 'study-almost');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'a');
    await closeApp(tester);
  });

  testWidgets("back from the round's end, and an old record keeps its earlier answers", (tester) async {
    final due = DateTime.now().subtract(const Duration(days: 2));
    final later = DateTime.now().add(const Duration(days: 9));
    await openWith(tester, {
      'Hello': (answers: 'rr', due: due),
      'Good morning': (answers: 'r', due: later),
      'Bread': (answers: 'r', due: later),
    });
    await tapKey(tester, 'deck-study-button');
    await answerCard(tester, 'almost');
    expect(find.byKey(const Key('study-done')), findsOneWidget);
    expect(answersOf(await recordsOf(tester), 'Hello'), 'rra');
    await tapKey(tester, 'study-undo');
    expect(find.byKey(const Key('study-done')), findsNothing);
    expect(showing('Hello'), isTrue);
    await tapKey(tester, 'study-right');
    expect(textOf(tester, 'study-score'), '1 of 1 right');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'rrr');
    await closeApp(tester);
  });

  testWidgets('leaving after going back keeps the first answer; a new round has nothing to go back to', (
    tester,
  ) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-study-button');
    await answerCard(tester, 'almost'); // Hello
    await tapKey(tester, 'study-undo');
    await tapKey(tester, 'study-close');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'a');
    await tapKey(tester, 'deck-pick-weak');
    await tapKey(tester, 'deck-study-button');
    expect(_undo, findsNothing);
    expect(showing('Hello'), isTrue);
    await answerCard(tester, 'right');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'ar', reason: 'an answer more, not one in its place');
    await tapKey(tester, 'study-undo');
    await tapKey(tester, 'study-wrong');
    expect(answersOf(await recordsOf(tester), 'Hello'), 'aw');
    await closeApp(tester);
  });

  testWidgets('the buttons carry their keys with a pointer', (tester) async {
    await openDeck(tester);
    await tapKey(tester, 'deck-study-button');
    expect(find.widgetWithText(KeyCap, 'Space'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    for (final key in ['1', '2', '3']) {
      expect(find.widgetWithText(KeyCap, key), findsOneWidget);
    }
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a phone shows no keys, until one of a keyboard is pressed', (tester) async {
    await openDeck(tester, size: const Size(400, 860));
    await tapKey(tester, 'deck-study-button');
    expect(find.byType(KeyCap), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('study-wrong')), findsOneWidget, reason: 'turned');
    expect(find.byType(KeyCap), findsNWidgets(3));
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets("a long round's end builds only the rows that show; the last one scrolls into view", (
    tester,
  ) async {
    final deck = StringBuffer('---\nnoteduo: flashcards\n---\n');
    for (var i = 0; i < 60; i++) {
      deck.write('\n> [!question]- Word $i\n> Palabra $i\n> <!--noteduo answers=w-->\n');
    }
    await openDeck(tester, size: const Size(400, 860), deck: '$deck');
    await tapKey(tester, 'deck-pick-all');
    await tapKey(tester, 'deck-study-button');
    for (var i = 0; i < 60; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(textOf(tester, 'study-score'), '60 of 60 right');
    expect(find.byKey(const Key('study-result-0')), findsOneWidget);
    expect(find.byKey(const Key('study-result-59'), skipOffstage: false), findsNothing);
    final list = find.descendant(of: find.byKey(const Key('study-done')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('study-result-59')), 600, scrollable: list.first);
    expect(find.byKey(const Key('study-result-59')).hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('study-back')).hitTestable(), findsOneWidget, reason: 'always there');
    await closeApp(tester);
  });
}
