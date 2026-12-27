// Home's Recent: a masonry of cards by default (the title and the note in miniature, internal 1282), a grid
// of equal cards, the list (rows with the folder and the time), picked in the title row and kept on this
// device; 12, then Show more; the cards glide to their new places when the window's width changes. On a
// fake vault of mock notes.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

final _notes = {
  'Ideas.md':
      '# Ideas\n\nA garden by the river, a shed for the bikes, a bench under the old tree. '
      'Maybe a pond with fish, and a path of flat stones down to the water.',
  'Projects/Plan.md': '# Plan\n\nThe roadmap.',
  'Projects/Budget.md':
      '# Budget\n\nRent, food, the train pass and the phone, then savings: a '
      'tenth of what comes in, every month, before anything else.',
  'Archive/Old.md': '# Old\n\nKept for the record.',
};

Future<void> _pump(
  WidgetTester tester, {
  Map<String, String>? notes,
  Map<String, Object?>? saved,
  Size? size,
}) async {
  await pumpNoteDuo(
    tester,
    await hostWith(notes ?? _notes),
    alphaOpen(),
    // Wider than a phone (its Recent is a row: internal 1085).
    size: size ?? const Size(1100, 1200),
    preferences: MemoryPreferencesStore(saved),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Recent is a masonry of cards: the title and the note, no folder', (tester) async {
    await _pump(tester);
    final card = _key('home-file-Projects/Budget.md');
    expect(find.descendant(of: card, matching: find.text('Budget')), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.textContaining('the train pass', findRichText: true)),
      findsOneWidget,
    );
    expect(find.descendant(of: card, matching: find.byIcon(FLucideIcons.fileText)), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Projects')),
      findsNothing,
      reason: 'no folder',
    );
    final lefts = {for (final path in _notes.keys) tester.getTopLeft(_key('home-file-$path')).dx};
    expect(lefts.length, greaterThan(1), reason: 'in columns');
    final sizes = {for (final path in _notes.keys) tester.getSize(_key('home-file-$path')).height};
    expect(sizes.length, greaterThan(1), reason: 'each as tall as its lines');
    expect(_key('home-layout-masonry'), findsOneWidget);

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Budget');
    await closeApp(tester);
  });

  testWidgets('a masonry card is as tall as its note, a long one cut, an empty one its title alone', (
    tester,
  ) async {
    await _pump(
      tester,
      notes: {
        'Empty.md': '# Empty\n',
        'Short.md': '# Short\n\nOne line.',
        'Long.md': '# Long\n\n${[for (var i = 0; i < 40; i++) 'Paragraph $i of a long note.'].join('\n\n')}',
        'Longer.md': '# Longer\n\n${[for (var i = 0; i < 90; i++) 'Paragraph $i of it.'].join('\n\n')}',
      },
    );
    double tall(String name) => tester.getSize(_key('home-file-$name.md')).height;
    expect(tall('Empty'), lessThan(tall('Short')));
    expect(tall('Short'), lessThan(tall('Long')));
    expect(tall('Long'), tall('Longer'), reason: 'both cut at the same height');
    await closeApp(tester);
  });

  testWidgets('a card resized with the page shows the same lines, only bigger or smaller', (tester) async {
    await _pump(tester, size: const Size(951, 1200));
    final card = _key('home-file-Projects/Budget.md');
    final words = find.descendant(
      of: card,
      matching: find.textContaining('the train pass', findRichText: true),
    );
    final laid = tester.renderObject<RenderBox>(words).size, wide = tester.getSize(card).width;
    final edge = tester.getRect(_key('sidebar-column'));
    final drag = await tester.startGesture(Offset(edge.right, 300), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(const Offset(8, 0));
      await tester.pump();
    }
    expect(tester.getSize(card).width, lessThan(wide));
    expect(tester.renderObject<RenderBox>(words).size, laid, reason: 'not wrapped again');
    await drag.up();
    await closeApp(tester);
  });

  testWidgets('a card is the phone page of its note scaled down: the same lines, whatever its width', (
    tester,
  ) async {
    final words = find.descendant(
      of: _key('home-file-Projects/Budget.md'),
      matching: find.textContaining('the train pass', findRichText: true),
    );
    final laid = <Size>[], shown = <double>[];
    for (final size in const [Size(390, 844), Size(1100, 1200)]) {
      await _pump(tester, size: size);
      laid.add(tester.renderObject<RenderBox>(words).size);
      shown.add(tester.getRect(words).width);
      await closeApp(tester);
    }
    expect(laid.first.width, greaterThan(300), reason: 'as wide as on a phone’s page');
    expect(laid.last.width, laid.first.width);
    expect(shown.first, lessThan(156), reason: 'inside its card');
  });

  testWidgets('a card shows a note embedded in its note, and no picture from the web', (tester) async {
    await _pump(
      tester,
      notes: {
        'Trip.md': '# Trip\n\n![[Packing]]\n\n![](https://example.com/a.png)\n',
        'Packing.md': 'A coat and boots.',
      },
    );
    final card = _key('home-file-Trip.md');
    Finder inside(Finder f) => find.descendant(of: card, matching: f);
    expect(inside(find.textContaining('A coat and boots', findRichText: true)), findsOneWidget);
    expect(inside(find.text('example.com', findRichText: true)), findsOneWidget);
    expect(inside(find.byType(Image)), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a cut note’s fade ends above its card’s bottom border', (tester) async {
    await _pump(tester, size: const Size(393, 852));
    final card = _key('home-file-Projects/Budget.md');
    final fades = find.descendant(
      of: card,
      matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter != null),
    );
    expect(tester.getRect(fades.first).bottom, lessThanOrEqualTo(tester.getRect(card).bottom - 1));
    await closeApp(tester);
  });

  testWidgets('the grid has cards of one size; the list rows; the pick is kept on this device', (
    tester,
  ) async {
    final store = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(_notes),
      alphaOpen(),
      preferences: store,
      size: const Size(1100, 900),
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('home-layout-grid'));
    await tester.pumpAndSettle();
    expect(store.saved?['home.recentLayout'], 'grid');
    final sizes = {for (final path in _notes.keys) tester.getSize(_key('home-file-$path'))};
    expect(sizes, hasLength(1), reason: 'equal cards');

    await tester.tap(_key('home-layout-list'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.saved?['home.recentLayout'], 'list');
    final row = _key('home-file-Projects/Budget.md');
    expect(
      find.descendant(of: row, matching: find.text('Projects')),
      findsOneWidget,
      reason: 'a row has its folder',
    );
    expect(
      find.textContaining('the train pass', findRichText: true),
      findsNothing,
      reason: 'rows have no first lines',
    );
    await closeApp(tester);
  });

  testWidgets('12 notes, then Show More brings 12 more', (tester) async {
    final many = {for (var i = 1; i <= 15; i++) 'Note $i.md': '# Note $i\n\nLine $i.'};
    await _pump(tester, notes: many, saved: {'recentLayout': 'list'});
    int shown() => find
        .byWidgetPredicate(
          (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('home-file-'),
        )
        .evaluate()
        .length;
    expect(shown(), 12);
    await tester.scrollUntilVisible(_key('home-show-more'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(_key('home-show-more'));
    await tester.pumpAndSettle();
    expect(shown(), 15);
    expect(_key('home-show-more'), findsNothing, reason: 'none left');
    await closeApp(tester);
  });

  testWidgets('when the window narrows, the cards are at their new places at once', (tester) async {
    await _pump(tester);
    Map<String, Offset> places() => {
      for (final path in _notes.keys) path: tester.getTopLeft(_key('home-file-$path')),
    };
    int columns(Map<String, Offset> at) => {for (final p in at.values) p.dx}.length;
    final before = places();
    tester.view.physicalSize = const Size(760, 1200) * tester.view.devicePixelRatio;
    await tester.pump();
    final after = places();
    expect(columns(after), lessThan(columns(before)), reason: 'fewer columns');
    await tester.pumpAndSettle();
    expect(places(), after);
    await closeApp(tester);
  });

  testWidgets(
    'a phone: Recent is one row of cards with the note in miniature, its kind\'s icon by the title',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        size: const Size(390, 844),
        notes: {
          ..._notes,
          'Words.md': '---\nnoteduo: flashcards\n---\n\n> [!question]- Hello\n> Hola\n',
          'Trip.md': '---\nkanban-plugin: board\n---\n\n## To do\n\n- [ ] Book the train\n',
        },
      );
      final row = find.descendant(of: _key('home-recent-row'), matching: find.byType(Scrollable)).first;
      Future<Finder> tile(String path) async {
        final t = _key('home-file-$path');
        tester.state<ScrollableState>(row).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(t, 80, scrollable: row);
        await tester.pumpAndSettle();
        return t;
      }

      expect(_key('home-layout-masonry'), findsNothing, reason: 'no layouts for a row');
      for (final (path, icon, label, words) in [
        ('Ideas.md', FLucideIcons.fileText, 'Ideas, Note', 'A garden by the river'),
        ('Words.md', AppIcons.flashcards, 'Words, Flashcards', 'Hello'),
        ('Trip.md', AppIcons.kanban, 'Trip, Kanban', 'Book the train'),
      ]) {
        final t = await tile(path);
        Finder inside(Finder f) => find.descendant(of: t, matching: f);
        expect(inside(find.byIcon(icon)), findsOneWidget, reason: path);
        expect(find.bySemanticsLabel(label), findsOneWidget);
        final title = tester.getRect(inside(find.text(path.split('.').first)));
        final preview = tester.getRect(inside(find.textContaining(words, findRichText: true)));
        expect(preview.top, greaterThan(title.bottom), reason: 'the note under its title');
      }
      final deck = await tile('Words.md');
      expect(
        find.descendant(of: deck, matching: find.textContaining('Hola', findRichText: true)),
        findsNothing,
        reason: 'a card’s answer stays folded, as in the note',
      );
      final budget = await tile('Projects/Budget.md');
      expect(
        find.descendant(of: budget, matching: find.text('Budget', findRichText: true)),
        findsOneWidget,
        reason: 'the title once: not its heading too',
      );
      await tester.tap(budget);
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Budget');
      await closeApp(tester);
      semantics.dispose();
    },
  );

  testWidgets('a phone: a note changed shows its new words in its card', (tester) async {
    await _pump(tester, size: const Size(390, 844), notes: {'Plan.md': '# Plan\n\nThe roadmap.'});
    expect(find.textContaining('The roadmap', findRichText: true), findsOneWidget);
    final session = sessionOf(tester);
    await session.vault.writeText(VaultPath('Plan.md'), '# Plan\n\nThe train first.');
    await tester.pumpAndSettle();
    expect(find.textContaining('The train first', findRichText: true), findsOneWidget);
    await closeApp(tester);
  });

  for (final phone in [true, false]) {
    final notes = {
      'To-do.md': '- [ ] Call the bank',
      'Events/Work/Call.md': '---\nstart: 2026-12-24\n---\n',
      'Ideas.md': '# Ideas\n\nA garden.',
    };
    final size = phone ? const Size(390, 844) : null;
    testWidgets('events and To-do.md stay out of Recent, as of Files (phone: $phone)', (tester) async {
      await _pump(tester, notes: notes, size: size);
      expect(_key('home-file-Ideas.md'), findsOneWidget);
      expect(_key('home-file-To-do.md'), findsNothing);
      expect(_key('home-file-Events/Work/Call.md'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('…and are there when Settings shows them (phone: $phone)', (tester) async {
      await _pump(tester, notes: notes, size: size, saved: {'planner.showFiles': true});
      expect(_key('home-file-To-do.md'), findsOneWidget);
      expect(_key('home-file-Events/Work/Call.md'), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a card draws the note, not its Markdown: a table, a checkbox, code, a callout', (
    tester,
  ) async {
    await _pump(
      tester,
      notes: {
        'Trip.md':
            '# Trip\n\n| Day | City |\n| --- | --- |\n| Friday | Rome |\n\n- [x] Tickets\n\n'
            '> [!tip] Early\n> Go at dawn\n\n```dart\nfinal a = 1;\n```\n',
      },
    );
    final card = _key('home-file-Trip.md');
    Finder inside(Finder f) => find.descendant(of: card, matching: f);
    expect(inside(find.byType(Table)), findsOneWidget);
    expect(inside(find.byType(FCheckbox)), findsOneWidget);
    for (final words in ['Friday', 'Go at dawn', 'final a = 1;']) {
      expect(inside(find.textContaining(words, findRichText: true)), findsOneWidget, reason: words);
    }
    for (final mark in ['---', '[x]', '[!tip]', '```']) {
      expect(inside(find.textContaining(mark, findRichText: true)), findsNothing, reason: mark);
    }
    await tester.tap(inside(find.byType(FCheckbox)), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Trip', reason: 'a tap on its box opens the note');
    await closeApp(tester);
  });
}
