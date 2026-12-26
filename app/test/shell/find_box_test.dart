// Find in this page with room: a box over the page's top right corner, with Replace behind its ›;
// the columns and the page stay as they are. Mock files in memory.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/note_mode.dart';
import 'package:note_duo/editor/view/line_painters.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));
String _count(WidgetTester tester) => tester.widget<Text>(_key('page-find-count')).data!;

double _column(WidgetTester tester, String side) =>
    tester.getSize(find.byKey(ValueKey('$side-column'))).width;

NoteEditorState _editor(WidgetTester tester) => tester.state(find.byType(NoteEditor));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_key(key), text);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final filler = [for (var i = 0; i < 80; i++) 'Line $i of the long middle.'].join('\n\n');
  final fruit =
      '---\ntags: [apple]\n---\n# Fruit\n\nAn apple a day. **Apple** pie.\n\n$filler\n\nThe last APPLE.\n';
  final notes = {'Fruit.md': fruit, 'Other.md': '# Other\n\nNothing here.'};

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1200, 800),
    String path = 'Fruit.md',
  }) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: size);
    tabsOf(tester).open(note(path));
    await tester.pumpAndSettle();
  }

  /// The note's line with [words], and the middle of the page under its bars.
  double lineAt(WidgetTester tester, String words) {
    final editor = _editor(tester);
    return editor.caretRect(editor.document.doc.text.lastIndexOf(words))!.center.dy;
  }

  testWidgets('a box over the page’s corner: nothing moves, the match shown comes to the middle', (
    tester,
  ) async {
    await open(tester);
    final page = tester.getRect(find.byType(NoteEditor));
    await openFind(tester);
    expect(tester.getRect(find.byType(NoteEditor)), page);
    expect(_column(tester, 'inspector'), 0);
    final box = tester.getRect(_key('page-find'));
    expect(page.contains(box.topLeft) && page.contains(box.bottomRight), isTrue);
    expect(box.center.dx, greaterThan(page.center.dx));
    expect(box.center.dy, lessThan(page.center.dy));
    expectClear(tester, _key('page-find'), find.byType(NoteStrip));
    for (final key in ['page-find-previous', 'page-find-next', 'page-find-done', 'page-find-more']) {
      expectOnScreen(tester, _key(key));
      expect(_key(key).hitTestable(), findsOneWidget);
    }
    // It has the focus: what is typed goes there.
    tester.testTextInput.enterText('Line 40');
    await tester.pumpAndSettle();
    expect(_count(tester), '1 of 1');
    expect(lineAt(tester, 'Line 40'), closeTo(page.center.dy, 40));
    await _type(tester, 'page-find-field', 'Line 42 ');
    expect(lineAt(tester, 'Line 42 '), closeTo(page.center.dy, 40), reason: 'it was on the screen already');

    await _type(tester, 'page-find-field', 'apple');
    expect(_count(tester), '3 of 3', reason: 'from where the page is');
    await _tap(tester, _key('page-find-next'));
    expect(_count(tester), '1 of 3');
    await press(tester, LogicalKeyboardKey.keyG, meta: true);
    expect(_count(tester), '2 of 3');
    await _tap(tester, _key('page-find-previous'));
    expect(_count(tester), '1 of 3');

    await _type(tester, 'page-find-field', 'pear');
    expect(_count(tester), 'No results');
    await _tap(tester, _key('page-find-done'));
    expect(_key('page-find'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the match shown is marked apart from the others, and grows a moment', (tester) async {
    await open(tester);
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    FoundPainter shown() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<FoundPainter>()
        .singleWhere((p) => p.found.current >= 0);
    expect(shown().styles.found, isNot(shown().styles.foundCurrent));
    expect(shown().found.pop.value, 0);
    await tester.tap(_key('page-find-next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(shown().found.pop.value, greaterThan(0.5));
    await tester.pumpAndSettle();
    expect(shown().found.pop.value, 0);
    await closeApp(tester);
  });

  testWidgets('Replace takes the one shown and goes on; Replace All the rest, one undo each', (tester) async {
    await open(tester);
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    expect(_key('page-find-with'), findsNothing);
    await _tap(tester, _key('page-find-more'));
    for (final key in ['page-find-with', 'page-find-replace', 'page-find-replace-all']) {
      expectOnScreen(tester, _key(key));
    }
    await _type(tester, 'page-find-with', 'apple tree');
    await _tap(tester, _key('page-find-replace'));
    final document = _editor(tester).document;
    expect(document.doc.text, fruit.replaceFirst('An apple', 'An apple tree'));
    expect(_count(tester), '2 of 3', reason: 'on to the next, not the one just put there');

    await _type(tester, 'page-find-with', 'pear');
    final before = document.doc.text;
    await _tap(tester, _key('page-find-replace-all'));
    expect(document.doc.text, startsWith('---\ntags: [apple]\n---\n'), reason: 'the properties stay');
    expect(document.doc.text, contains('An pear tree a day. **pear** pie.'));
    expect(document.doc.text, endsWith('The last pear.\n'));
    expect(_count(tester), 'No results');
    document.undo();
    expect(document.doc.text, before);
    document.undo();
    expect(document.doc.text, fruit);
    await tester.pumpAndSettle();

    await document.flush();
    expect(await sessionOf(tester).vault.readText(VaultPath('Fruit.md')), fruit);
    await closeApp(tester);
  });

  testWidgets('Replace All leaves links’ addresses; Source mode, where they show, finds them', (
    tester,
  ) async {
    const links = 'An apple: [apple pie](https://apple.com) and [[Apple|apple tree]].\n';
    await pumpNoteDuo(tester, await hostWith({'Links.md': links}), alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Links.md'));
    await tester.pumpAndSettle();
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    expect(_count(tester), '1 of 3');
    final modes = containerOf(tester).read(noteModesProvider.notifier);
    modes.choose(VaultPath('Links.md'), NoteMode.source);
    await tester.pumpAndSettle();
    expect(_count(tester), '1 of 5');
    modes.choose(VaultPath('Links.md'), NoteMode.livePreview);
    await tester.pumpAndSettle();
    expect(_count(tester), '1 of 3');

    await _tap(tester, _key('page-find-more'));
    await _type(tester, 'page-find-with', 'pear');
    await _tap(tester, _key('page-find-replace-all'));
    expect(
      _editor(tester).document.doc.text,
      'An pear: [pear pie](https://apple.com) and [[Apple|pear tree]].\n',
    );
    await closeApp(tester);
  });

  testWidgets('reading, there is nothing to replace', (tester) async {
    await open(tester);
    containerOf(tester).read(noteModesProvider.notifier).choose(VaultPath('Fruit.md'), NoteMode.reading);
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    expect(_count(tester), '1 of 3');
    expect(_key('page-find-more'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the sidebar and the outline stay as they were; another page has no box', (tester) async {
    await open(tester);
    await _tap(tester, _key('toggle-inspector'));
    final sides = [
      for (final side in ['sidebar', 'inspector']) _column(tester, side),
    ];
    await openFind(tester);
    expect(_key('outline-panel'), findsOneWidget);
    expect([
      for (final side in ['sidebar', 'inspector']) _column(tester, side),
    ], sides);
    tabsOf(tester).open(note('Other.md'));
    await tester.pumpAndSettle();
    expect(_key('page-find'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('narrowed to a phone’s width and back, what is looked for stays', (tester) async {
    await open(tester);
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    tester.view.physicalSize = const Size(400, 800) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_key('page-find-count')).data, '1 of 3', reason: 'the phone’s bar');
    expect(_key('page-find-next').hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(1200, 800) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(_count(tester), '1 of 3');
    await _tap(tester, _key('page-find-done'));
    expect(_key('page-find'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a canvas: no Replace, the next match glides in', (tester) async {
    Map<String, Object> text(String id, String text, int x) => {
      'id': id, 'type': 'text', 'text': text, 'x': x, 'y': 0, 'width': 200, 'height': 80, //
    };
    final board = jsonEncode({
      'nodes': [text('a', '# An apple', 0), text('b', 'A banana', 300), text('far', 'Apple far away', 5000)],
      'edges': <Object>[],
    });
    await pumpNoteDuo(
      tester,
      await hostWith({...notes, 'Board.canvas': board}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
    await tester.pumpAndSettle();
    await openFind(tester);
    await _type(tester, 'page-find-field', 'apple');
    expect(_count(tester), '1 of 2');
    expect(_key('page-find-more'), findsNothing);
    final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    final before = state.viewport.offset;
    await _tap(tester, _key('page-find-next'));
    expect((state.viewport.offset - before).distance, greaterThan(1000));
    await closeApp(tester);
  });

  testWidgets('two sides: each has its own box over its own page', (tester) async {
    await open(tester, size: const Size(1700, 900));
    tabsOf(tester).open(note('Other.md'), newTab: true);
    await tester.pumpAndSettle();
    tabsOf(tester).splitOff(workspaceOf(tester).activeTab.id);
    await tester.pumpAndSettle();
    await openFind(tester);
    await _type(tester, 'page-find-field', 'nothing');
    expect(_count(tester), '1 of 1');
    final other = tester.getRect(find.byType(NoteEditor).last), box = tester.getRect(_key('page-find'));
    expect(other.contains(box.topLeft) && other.contains(box.bottomRight), isTrue);

    await _tap(tester, find.textContaining('An apple', findRichText: true).first);
    expect(workspaceOf(tester).activeTab.destination.title, 'Fruit');
    expect(tester.getRect(_key('page-find')), box, reason: 'it stays with its page');
    await openFind(tester);
    expect(_key('page-find'), findsNWidgets(2));
    await closeApp(tester);
  });
}
