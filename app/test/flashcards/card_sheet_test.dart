// Adding cards to a deck: the row at each section's end and New Section open a sheet whose two
// fields are the card's halves; Add puts the card at the end of its section and leaves the sheet
// open for the next; words not added yet are never lost unasked.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../shell/support.dart';
import 'support.dart';

String _deck(WidgetTester tester) => sessionOf(tester).documents.openText(VaultPath('Spanish.md'))!;

String _field(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText)))
    .controller
    .text;

Future<void> _type(WidgetTester tester, {String? front, String? back}) async {
  if (front != null) await tester.enterText(find.byKey(const Key('card-front')), front);
  if (back != null) await tester.enterText(find.byKey(const Key('card-back')), back);
  await tester.pump();
}

final _sheet = find.byKey(const Key('card-sheet'));

/// A tap beside the sheet: the strip over it, the window's edge.
Future<void> _tapBeside(WidgetTester tester) async {
  await tester.tapAt(const Offset(200, 4));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a section’s row adds to that section; the sheet stays, emptied, for the next card', (
    tester,
  ) async {
    await openDeck(tester);
    expect(find.text('Add to Greetings'), findsOneWidget);
    expect(find.text('Add to Food'), findsOneWidget);
    await tapKey(tester, 'deck-add-to-0');
    expect(_sheet, findsOneWidget);
    await _type(tester, back: 'Gracias');
    await tapKey(tester, 'card-save');
    expect(_deck(tester), spanish, reason: 'no question yet: nothing to add');
    await _type(tester, front: 'Thank you', back: 'Gracias\n\n*muchas*');
    await tapKey(tester, 'card-save');
    expect(_sheet, findsOneWidget);
    expect([_field(tester, 'card-front'), _field(tester, 'card-back')], ['', '']);
    const added = '> [!question]- Thank you\n> Gracias\n>\n> *muchas*\n';
    expect(_deck(tester), spanish.replaceFirst('\n# Food', '\n$added\n# Food'));

    // The next one, by key, to the other section.
    await tapKey(tester, 'card-section-1');
    await _type(tester, front: 'Water', back: 'Agua');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_deck(tester), endsWith('> Pan\n\n> [!question]- Water\n> Agua\n'));
    expect(_sheet, findsOneWidget);
    await tapKey(tester, 'card-close');
    expect(_sheet, findsNothing, reason: 'nothing typed: it just closes');
    await closeApp(tester);
  });

  testWidgets('New Section: its heading comes with its first card', (tester) async {
    await openDeck(tester);
    await tester.ensureVisible(find.byKey(const Key('deck-new-section')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'deck-new-section');
    await tester.enterText(find.byType(EditableText).last, 'Colours');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    expect(_deck(tester), spanish, reason: 'no card yet, no heading');
    await _type(tester, front: 'Red', back: 'Rojo');
    await tapKey(tester, 'card-save');
    await _type(tester, front: 'Blue', back: 'Azul');
    await tapKey(tester, 'card-save');
    expect(
      _deck(tester),
      '$spanish\n# Colours\n\n> [!question]- Red\n> Rojo\n\n> [!question]- Blue\n> Azul\n',
    );
    await tapKey(tester, 'card-close');
    expect(find.text('Add to Colours'), findsOneWidget);
    await closeApp(tester);
  });

  for (final size in const [Size(400, 860), Size(1200, 800)]) {
    testWidgets('words not added are never lost unasked (${size.width.round()} wide)', (tester) async {
      await openDeck(tester, size: size);
      final add = find.byKey(const Key('deck-add-to-1'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      for (final key in ['card-close', 'card-section-0', 'card-front', 'card-back']) {
        expectOnScreen(tester, find.byKey(Key(key)));
      }
      await _type(tester, front: 'Wine', back: 'Vino');

      await tapKey(tester, 'card-close');
      await tapKey(tester, 'cancel-keep');
      expect(_field(tester, 'card-front'), 'Wine');

      await _tapBeside(tester);
      expect(find.text('Discard this card?'), findsOneWidget);
      await tapKey(tester, 'card-keep');
      expect([_field(tester, 'card-front'), _field(tester, 'card-back')], ['Wine', 'Vino']);
      await tapKey(tester, 'card-save');
      expect(_deck(tester), endsWith('> Pan\n\n> [!question]- Wine\n> Vino\n'), reason: 'its section too');

      await _type(tester, front: 'Beer');
      await _tapBeside(tester);
      await tapKey(tester, 'card-discard');
      expect(_sheet, findsNothing);
      expect(_deck(tester), isNot(contains('Beer')));
      await closeApp(tester);
    });
  }

  testWidgets('an edited card asks too, and Save closes the sheet', (tester) async {
    await openDeck(tester);
    await tester.tap(find.byKey(const ValueKey('deck-card-0')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'deck-card-edit');
    expect(find.byKey(const Key('card-section-0')), findsNothing, reason: 'it stays where it is');
    await _type(tester, back: '¡Hola!');
    await _tapBeside(tester);
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tapKey(tester, 'card-keep');
    await tapKey(tester, 'card-save');
    expect(_sheet, findsNothing);
    expect(_deck(tester), spanish.replaceFirst('> Hola', '> ¡Hola!'));
    await closeApp(tester);
  });
}
