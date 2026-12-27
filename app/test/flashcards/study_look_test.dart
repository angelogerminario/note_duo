// How a card being studied is laid out (internal 1954): the question over the answer, each in its
// own part, paragraphs centred, a list at its start; it stands out on the page around it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';

import '../shell/support.dart';
import 'support.dart';

const _deck = '''---
noteduo: flashcards
---

> [!question]- Hello
> Hola

> [!question]- Fruit
> - Pera
> - Uva
''';

void main() {
  testWidgets('the text is larger on a card with a lot of room', (tester) async {
    final tall = <double>[];
    for (final size in const [Size(1200, 800), Size(1200, 1300)]) {
      await openDeck(tester, size: size, deck: _deck);
      await tapKey(tester, 'deck-study-button');
      tall.add(tester.getSize(find.textContaining('Hello', findRichText: true).hitTestable()).height);
      await closeApp(tester);
    }
    expect(tall.last, greaterThan(tall.first));
  });

  for (final size in const [Size(400, 860), Size(1200, 800)]) {
    testWidgets('a turned card at ${size.width}: the question as large, then the answer', (tester) async {
      await openDeck(tester, size: size, deck: _deck);
      await tapKey(tester, 'deck-study-button');
      final asked = find.byKey(const Key('study-asked')), told = find.byKey(const Key('study-told'));
      Finder words(String text) => find.textContaining(text, findRichText: true).hitTestable();
      final before = tester.getSize(words('Hello')).height;
      await tapKey(tester, 'study-show');
      final card = tester.getRect(find.byKey(const Key('study-card')));
      expect(tester.getSize(words('Hello')).height, before, reason: 'the question keeps its size');
      expect(tester.getRect(asked).bottom, lessThan(tester.getRect(told).top));
      expect(tester.getRect(told).bottom, lessThan(card.bottom));
      expect(tester.getCenter(words('Hello')).dx, moreOrLessEquals(card.center.dx, epsilon: 1));
      expect(tester.getCenter(words('Hola')).dx, moreOrLessEquals(card.center.dx, epsilon: 1));

      final context = tester.element(asked);
      expect(context.theme.colors.card, isNot(PageGroups.ground(context)), reason: 'the card stands out');

      await tapKey(tester, 'study-right');
      await tapKey(tester, 'study-show');
      expect(
        tester.getTopLeft(words('Pera')).dx,
        moreOrLessEquals(tester.getTopLeft(words('Uva')).dx, epsilon: 1),
        reason: "a list's lines start together",
      );
      await closeApp(tester);
    });
  }
}
