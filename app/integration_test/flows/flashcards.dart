// Simulator only (scripts/test-ui.sh) — never run against a real vault. A deck of
// flashcards on the test vault (mock files only; with
// `--dart-define=SHOTS=true`, a picture of each step): Home's New, the test vault's
// deck with its four counts and Study, its answers covered and one shown, a card added to its
// section on the sheet, the deck's ⋯ menu, a round left (a phone: with ‹ and a swipe from the left
// edge, internal 1384; an iPad: with ✕), a Study round to its end with Wrong, Almost, Right and a
// swipe, each card flipping over (internal 1383), the last answer taken back, its records in the
// note (internal 1381), the ones on top practiced, then All to the deck caught up. An iPad has no
// ‹ ⋯ over the page: the deck's own ⋯ and the round's ✕ are used there.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:obsidian_md/obsidian_md.dart' show parseFlashcards;
import 'package:vault/vault.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets("the test vault's deck: today's panel, hidden answers, a Study round, caught up", (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    ProviderContainer container() => ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    Future<void> tap(String key) async {
      await tapVisible(tester, find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    // A button of the deck's, from the deck's top: scrolled to the screen's top (`tapVisible`),
    // it would sit under the phone's bar (its ⋯, or its title).
    Future<void> tapAtTop(String key) async {
      final list = find.descendant(of: find.byKey(const Key('deck-page')), matching: find.byType(Scrollable));
      tester.state<ScrollableState>(list.first).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    await pumpUntil(tester, homeNew);
    await tester.pumpAndSettle();
    await shot(tester, 'home-tiles');

    container().read(workspaceProvider.notifier).open(NoteDestination(VaultPath('Demo/Flashcards.md')));
    await pumpUntil(tester, find.byKey(const Key('deck-page')));
    await tester.pumpAndSettle();
    expect(find.text('6 cards in Spanish and Science'), findsOneWidget);
    expect(find.text('Study 6 New Cards'), findsOneWidget);
    final phone = find.byKey(const Key('phone-more')).evaluate().isNotEmpty;
    final hidden = find.byKey(const Key('deck-hidden-answer'));
    expect(hidden, findsNWidgets(6), reason: 'the answers covered before studying');
    await shot(tester, 'deck');

    await tap('deck-card-0');
    expect(hidden, findsNWidgets(5));
    expect(find.byKey(const Key('deck-card-edit')), findsOneWidget);
    await shot(tester, 'deck-hidden');
    await tapAtTop('deck-hide-answers');
    expect(hidden, findsNothing, reason: 'the eye shows them all');
    await tapAtTop('deck-hide-answers');

    // A card added at Spanish's end, then taken back.
    await tap('deck-add-to-0');
    await pumpUntil(tester, find.byKey(const Key('card-front')));
    await tester.enterText(find.byKey(const Key('card-front')), 'Good night');
    await tester.enterText(find.byKey(const Key('card-back')), 'Buenas noches');
    await tester.pumpAndSettle();
    await shot(tester, 'card-sheet');
    await tester.tap(find.byKey(const Key('card-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card-sheet')), findsOneWidget, reason: 'open for the next one');
    await tester.tap(find.byKey(const Key('card-close')));
    await tester.pumpAndSettle();
    expect(find.text('7 cards in Spanish and Science', skipOffstage: false), findsOneWidget);
    await tap('deck-card-3');
    await tap('deck-card-delete');
    expect(find.text('6 cards in Spanish and Science', skipOffstage: false), findsOneWidget);

    await tapAtTop(phone ? 'phone-more' : 'deck-menu');
    expect(find.byKey(const Key('deck-shuffle')), findsOneWidget);
    await shot(tester, 'deck-menu');
    await tester.tapAt(const Offset(4, 400)); // closes it
    await tester.pumpAndSettle();

    // A round goes back to the deck: a phone with ‹ and with a swipe from the left edge, a wider
    // window with ✕.
    await tapAtTop('deck-study-button');
    await tap(phone ? 'tab-back' : 'study-close');
    expect(find.byKey(const Key('study-view')), findsNothing);
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    if (phone) {
      await tapAtTop('deck-study-button');
      await tester.timedDragFrom(
        const Offset(4, 400),
        const Offset(300, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('study-view')), findsNothing);
      expect(find.byKey(const Key('deck-page')), findsOneWidget, reason: 'the deck, not the page before it');
    }

    await tapAtTop('deck-study-button');
    await shot(tester, 'study');
    await tap('study-show');
    await shot(tester, 'study-answer');
    await tap('study-wrong'); // Hello comes back 3 cards later
    await tap('study-show');
    await tap('study-right'); // Thank you, by mistake: taken back
    await tap('study-undo');
    await tap('study-almost'); // done for the round
    await tap('study-show');
    // A swipe to the right: Right.
    await tester.drag(find.byKey(const Key('study-card')), const Offset(260, 0));
    await tester.pumpAndSettle();
    var answered = 3;
    while (find.byKey(const Key('study-done')).evaluate().isEmpty) {
      await tap('study-show');
      if (answered == 6) await shot(tester, 'study-long');
      await tap('study-right');
      answered++;
    }
    expect(answered, 7);
    expect(find.text('4 of 6 right'), findsOneWidget);
    expect(find.byKey(const Key('study-missed')), findsOneWidget);
    await shot(tester, 'study-done');
    await tap('study-missed');
    for (var i = 0; find.byKey(const Key('study-done')).evaluate().isEmpty; i++) {
      expect(i, lessThan(6));
      await tap('study-show');
      await tap('study-right');
    }
    await tap('study-back');
    expect(find.byKey(const Key('deck-page')), findsOneWidget);
    // Hello, Thank you: not Right the first time.
    expect(tester.widget<Text>(find.byKey(const Key('deck-number-weak'))).data, '2');
    await shot(tester, 'deck-standing');
    // Each card's record is a line of its own in the note.
    final vault = container().read(openVaultProvider).value!.vault;
    await tester.pump(const Duration(seconds: 2));
    final text = await vault.readText(VaultPath('Demo/Flashcards.md'));
    expect(parseFlashcards(text).where((card) => card.record['answers'] != null), hasLength(6));
    expect(await vault.readMetadata('flashcards'), isNull);

    // Every card known for days: nothing due; All goes through them anyway.
    await tapAtTop('deck-pick-all');
    await tapAtTop('deck-study-button');
    for (var i = 0; find.byKey(const Key('study-done')).evaluate().isEmpty; i++) {
      expect(i, lessThan(8));
      await tap('study-show');
      await tap('study-right');
    }
    await shot(tester, 'all-done');
    await tap('study-back');
    expect(find.textContaining('Next card due'), findsOneWidget);
    await shot(tester, 'caught-up');
  });
}
