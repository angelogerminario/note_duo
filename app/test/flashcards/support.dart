// What the tests of a deck being studied share: a deck of three cards, answering, its records.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:obsidian_md/obsidian_md.dart' show parseFlashcards;
import 'package:vault/vault.dart';

import '../shell/support.dart';

const spanish = '''---
noteduo: flashcards
---

# Greetings

> [!question]- Hello
> Hola

> [!question]- Good morning
> Buenos días

# Food

> [!question]- Bread
> Pan
''';

Future<void> openDeck(WidgetTester tester, {Size size = const Size(1200, 800), String deck = spanish}) async {
  await pumpNoteDuo(tester, await hostWith({'Spanish.md': deck}), alphaOpen(), size: size);
  tabsOf(tester).open(note('Spanish.md'));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Shows the card in front's answer and answers [answer] (`wrong`, `almost`, `right`).
Future<void> answerCard(WidgetTester tester, String answer) async {
  await tapKey(tester, 'study-show');
  await tapKey(tester, 'study-$answer');
}

/// The question of the card in front.
bool showing(String question) => find
    .descendant(of: find.byKey(const Key('study-card')), matching: find.textContaining(question))
    .evaluate()
    .isNotEmpty;

/// The deck's saved record lines, by card front (a card without one left out).
Future<Map<String, Map<String, String>>> recordsOf(WidgetTester tester, [String path = 'Spanish.md']) async {
  await tester.pump(const Duration(seconds: 1)); // saved as typing is
  final text = await sessionOf(tester).vault.readText(VaultPath(path));
  return {
    for (final card in parseFlashcards(text))
      if (card.record.isNotEmpty) card.front: card.record,
  };
}

String answersOf(Map<String, Map<String, String>> records, String card) => records[card]!['answers']!;

/// The deck's open note.
NoteDocument deckDocument(WidgetTester tester) => sessionOf(
  tester,
).documents.documents.whereType<NoteDocument>().singleWhere((d) => d.path.value == 'Spanish.md');

String textOf(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

typedef Answered = Map<String, ({String answers, DateTime? due})>;

/// A card's record as the old records file had it: its answers (letters), and when it is due if
/// scheduled.
Map<String, Object?> oldRecord(({String answers, DateTime? due}) card) => {
  'answers': card.answers,
  'at': DateTime.now().toUtc().subtract(const Duration(days: 3)).toIso8601String(),
  if (card.due case final due?)
    'schedule': {
      'due': due.toUtc().toIso8601String(),
      'phase': 'review',
      'stability': 3.0,
      'difficulty': 5.0,
    },
};

/// [spanish] with [cards]' record lines under them.
String deckWith(Answered cards) {
  var text = spanish;
  for (final MapEntry(key: front, value: card) in cards.entries) {
    final at = DateTime.now().toUtc().subtract(const Duration(days: 3));
    String t(DateTime d) => '${d.toUtc().toIso8601String().split('.').first}Z';
    final fields = [
      'answers=${card.answers}',
      'at=${t(at)}',
      if (card.due case final due?) ...['due=${t(due)}', 'phase=review', 'stability=3', 'difficulty=5'],
    ];
    final line = text.indexOf('\n', text.indexOf('- $front\n') + front.length + 3) + 1;
    text = '${text.substring(0, line)}> <!--noteduo ${fields.join(' ')}-->\n${text.substring(line)}';
  }
  return text;
}

Future<void> openWith(WidgetTester tester, Answered cards, {Map<String, String> more = const {}}) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'Spanish.md': deckWith(cards), ...more}),
    alphaOpen(),
    size: const Size(1200, 800),
  );
  tabsOf(tester).open(note('Spanish.md'));
  await tester.pumpAndSettle();
}

/// The deck's own ⋯ (a wide window's) and [item] in it.
Future<void> deckMenuItem(WidgetTester tester, String item) async {
  await tapKey(tester, 'deck-menu');
  await tapKey(tester, item);
}

/// How the deck stands, as its bar says it to a screen reader.
Finder standingBar(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

String studyWords(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(const Key('deck-study-button')), matching: find.byType(Text)),
    )
    .data!;

String countOf(WidgetTester tester, String kind) => textOf(tester, 'deck-number-$kind');
