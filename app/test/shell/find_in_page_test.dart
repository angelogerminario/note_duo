// Find in this page on a phone: ⋯ › Find and ⌘F open a bar floating at the bottom of a note or a
// canvas (elsewhere the quick switcher); "n of m", ⌃ ⌄, ↵, ⌘G and ⇧⌘G step through the matches,
// which the page paints (a note's words, rings round a board's cards) and brings to the middle; × and
// esc close it. With room it is a box over the page: find_box_test.dart. Mock files in memory.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/board_find.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/board/canvas_toolbar.dart';
import 'package:note_duo/editor/view/line_painters.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));

String _count(WidgetTester tester) => tester.widget<Text>(_key('page-find-count')).data!;

/// The note's lines painting matches, and how many of them hold the one shown.
Iterable<FoundPainter> _painted(WidgetTester tester) =>
    tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter).whereType<FoundPainter>();

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_key('page-find-field'), text);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  group('PageFind', () {
    test('steps round, drops an old answer, closes clean', () {
      final find = PageFind()..show();
      expect(find.isOpen, isTrue);
      find.search('ab');
      find.found('a', 9); // typed on since
      expect(find.count, 0);
      find.found('ab', 3, current: 2);
      expect((find.count, find.current, find.moves), (3, 2, 1));
      find.next();
      expect(find.current, 0);
      find.previous();
      expect(find.current, 2);
      find.found('ab', 0);
      expect(find.current, -1);
      find.close();
      expect((find.isOpen, find.query, find.count), (false, '', 0));
      find.dispose();
    });

    test('findAll: any case, from an offset', () {
      expect(findAll('Apple apple APPLE', 'apple'), [(0, 5), (6, 11), (12, 17)]);
      expect(findAll('Apple apple', 'apple', from: 1), [(6, 11)]);
      expect(findAll('a.b', '.'), [(1, 2)]);
      expect(findAll('abc', '  '), isEmpty);
    });
  });

  final filler = [for (var i = 0; i < 80; i++) 'Line $i of the long middle.'].join('\n\n');
  final notes = {
    'Fruit.md':
        '---\ntags: [apple]\n---\n# Fruit\n\nAn apple a day.\n\nApple pie.\n\n$filler\n\nThe last APPLE.',
    'Other.md': '# Other\n\nNothing here.',
  };

  testWidgets('a note: Find opens the bar, the words are painted, the steps scroll, × closes', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    tabsOf(tester).open(note('Fruit.md'));
    await tester.pumpAndSettle();
    expect(_key('page-find'), findsNothing);

    await openFind(tester);
    expect(_key('page-find'), findsOneWidget);
    expect(_key('command-dialog'), findsNothing, reason: 'not the quick switcher');
    await _type(tester, 'apple');
    expect(_count(tester), '1 of 3', reason: 'the properties left out');
    expect(_painted(tester).where((p) => p.found.current >= 0), hasLength(1));
    expect(_painted(tester).length, 2, reason: 'two lines on the screen have matches');

    final scroll = find.descendant(of: find.byType(NoteEditor), matching: find.byType(Scrollable)).first;
    double offset() => tester.state<ScrollableState>(scroll).position.pixels;
    await _tap(tester, 'page-find-next');
    expect(_count(tester), '2 of 3');
    expect(offset(), 0, reason: 'the note’s top can’t go further down');
    await _tap(tester, 'page-find-next');
    expect(_count(tester), '3 of 3');
    expect(offset(), greaterThan(200), reason: 'scrolled down to the last one');
    await _tap(tester, 'page-find-next');
    expect(_count(tester), '1 of 3', reason: 'round to the first');
    await _tap(tester, 'page-find-previous');
    expect(_count(tester), '3 of 3');

    await _type(tester, 'pear');
    expect(_count(tester), 'No results');
    expect(_painted(tester), isEmpty);
    await _type(tester, 'apple');
    await _tap(tester, 'page-find-done');
    expect(_key('page-find'), findsNothing);
    expect(_painted(tester), isEmpty);
    await closeApp(tester);
  });

  testWidgets('it floats at the bottom, over the keyboard and the note’s toolbar; the top stays', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(393, 852));
    tabsOf(tester).open(note('Fruit.md'));
    await tester.pumpAndSettle();
    final top = tester.getRect(_key('phone-more'));
    await openFind(tester);
    expect(tester.getRect(_key('phone-more')), top);
    expect(_key('phone-more').hitTestable(), findsOneWidget);
    final bar = _key('page-find');
    expect(tester.getRect(bar).top, greaterThan(852 / 2));
    for (final key in ['page-find-field', 'page-find-done']) {
      expectOnScreen(tester, _key(key));
      expectHittable(tester, _key(key));
    }

    tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(bar).bottom, lessThan(852 - 300));
    await _type(tester, 'apple');
    await _tap(tester, 'page-find-previous'); // the last one, at the note's end
    expect(_count(tester), '3 of 3');
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    final word = editor.caretRect(editor.document.doc.text.lastIndexOf('APPLE'))!;
    expect(word.bottom, lessThan(tester.getRect(bar).top), reason: 'the bar never covers the match');
    await _type(tester, 'Line 40');
    final line = editor.caretRect(editor.document.doc.text.indexOf('Line 40'))!;
    final free = (tester.getRect(_key('phone-more')).bottom + tester.getRect(bar).top) / 2;
    expect(line.center.dy, closeTo(free, 40), reason: 'in the middle of what the keyboard leaves');
    await _type(tester, 'apple');
    while (_count(tester) != '3 of 3') {
      await _tap(tester, 'page-find-next');
    }

    // A tap in the note: its toolbar takes the keyboard's top, the bar keeps over it.
    final last = editor.caretRect(editor.document.doc.text.lastIndexOf('APPLE'))!;
    await tester.tapAt(last.center - const Offset(0, 1));
    await tester.pumpAndSettle();
    expect(bar, findsOneWidget);
    final toolbar = tester.getRect(find.byType(PhoneToolbar));
    expect(tester.getRect(bar).bottom, lessThanOrEqualTo(toolbar.top));
    await _tap(tester, 'page-find-done');
    expect(bar, findsNothing);
    await closeApp(tester);
  });

  testWidgets('⌘F opens it, ↵ and ⌘G step on, ⇧⌘G back, esc closes; on Home ⌘F is ⌘O', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    tabsOf(tester).open(note('Fruit.md'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyF, meta: true);
    expect(_key('page-find'), findsOneWidget);
    await tester.enterText(_key('page-find-field'), 'apple');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_count(tester), '2 of 3');
    await press(tester, LogicalKeyboardKey.keyG, meta: true);
    expect(_count(tester), '3 of 3');
    await press(tester, LogicalKeyboardKey.keyG, meta: true, shift: true);
    expect(_count(tester), '2 of 3');
    await press(tester, LogicalKeyboardKey.escape);
    expect(_key('page-find'), findsNothing);

    tabsOf(tester).open(Destination.home);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyF, meta: true);
    expect(_key('command-dialog'), findsOneWidget, reason: 'no page to find in: the quick switcher');
    await press(tester, LogicalKeyboardKey.escape);
    await closeApp(tester);
  });

  testWidgets(
    'a canvas: cards, a note card’s note, a group, an arrow and handwriting, in reading order; it glides',
    (tester) async {
      Map<String, Object> text(String id, String text, int x, int y) => {
        'id': id,
        'type': 'text',
        'text': text,
        'x': x,
        'y': y,
        'width': 200,
        'height': 80,
      };
      final board = jsonEncode({
        'nodes': [
          {
            'id': 'g',
            'type': 'group',
            'label': 'Apple crate',
            'x': -40,
            'y': -40,
            'width': 600,
            'height': 400,
          },
          text('a', 'An apple', 0, 0),
          text('b', 'A banana', 300, 0),
          {'id': 'n', 'type': 'file', 'file': 'Fruit.md', 'x': 0, 'y': 200, 'width': 240, 'height': 120},
          {
            'id': 'd',
            'type': 'group',
            'label': 'Drawing',
            'x': 0,
            'y': 600,
            'width': 100,
            'height': 40,
            'noteduo': {
              'ink': {
                'v': 1,
                'x': 0,
                'y': 600,
                'w': 100,
                'h': 40,
                'text': 'apple pie',
                'textOf': '22a1ad54',
                'strokes': [
                  {'t': 'pen', 's': 3, 'p': '100 6100 128 300 300 0'},
                ],
              },
            },
          },
          text('far', 'Apple far away', 5000, 4000),
        ],
        'edges': [
          {
            'id': 'e',
            'fromNode': 'a',
            'fromSide': 'right',
            'toNode': 'b',
            'toSide': 'left',
            'label': 'apples',
          },
        ],
      });
      await pumpNoteDuo(tester, await hostWith({...notes, 'Board.canvas': board}), alphaOpen());
      tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
      await tester.pumpAndSettle();
      final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
      state.viewport.set(1, const Offset(100, 100));
      await tester.pump();

      await openFind(tester);
      await _type(tester, 'apple');
      await tester.pump(const Duration(milliseconds: 100)); // the notes are read
      await tester.pumpAndSettle();
      final matches = state.found.value.matches;
      expect(
        [for (final m in matches) m.id],
        ['g', 'a', 'e', 'n', 'd', 'far'],
        reason: 'top to bottom, then left',
      );
      expect(_count(tester), '1 of 6');
      expectClear(tester, find.byType(CanvasToolbar), _key('page-find'));
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.painter)
            .whereType<FoundRings>(),
        hasLength(1),
      );

      final before = state.viewport.offset;
      for (var i = 0; i < 5; i++) {
        await _tap(tester, 'page-find-next');
      }
      expect(_count(tester), '6 of 6');
      expect((state.viewport.offset - before).distance, greaterThan(1000), reason: 'glided to the far card');
      final far = state.matchRect((id: 'far', edge: false))!;
      final screen = state.viewport.toScreen(far.center);
      expect((state.visibleBoard().center - screen).distance, lessThan(2), reason: 'in the middle');

      await _tap(tester, 'page-find-done');
      expect(state.found.value.matches, isEmpty);
      await closeApp(tester);
    },
  );
}
