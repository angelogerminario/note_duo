// Note and web cards (live once selected), on a fake vault: a note card's note edited in place
// (saved to the note, not the canvas), Open in a tab, a double tap opening a file that isn't
// edited, a web card used in place, the title strip on file and web cards, and the board keeping
// its place when its tab goes back to it.
import 'dart:convert';

import 'package:flutter/widgets.dart' show Key, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../editor/support.dart' show insert, send;
import '../shell/support.dart';
import 'board_bar_test.dart' show tapDone;

final path = VaultPath('Cards.canvas');

Map<String, Object> node(String id, String type, String key, String value, int x, int y) => {
  'id': id,
  'type': type,
  key: value,
  'x': x,
  'y': y,
  'width': 200,
  'height': 100,
};

final cards = jsonEncode({
  'nodes': [
    node('n', 'file', 'file', 'Idea.md', 0, 0),
    node('p', 'file', 'file', 'Paper.pdf', 0, 160),
    node('w', 'link', 'url', 'https://obsidian.md', 260, 0),
    node('t', 'text', 'text', 'Text', 260, 160),
  ],
  'edges': <Object>[],
});

final files = {'Cards.canvas': cards, 'Idea.md': 'An idea\n', 'Other.md': 'Other\n'};

Future<CanvasBoardState> openCards(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith(files), alphaOpen());
  tabsOf(tester).open(CanvasDestination(path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, const Offset(100, 100));
  await tester.pump();
  return state;
}

Offset at(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + Offset(100 + x, 100 + y);

Future<void> doubleTap(WidgetTester tester, double x, double y) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tapAt(at(tester, x, y));
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(at(tester, x, y));
  await tester.pump();
  await tester.pump();
}

Future<void> select(WidgetTester tester, double x, double y) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tapAt(at(tester, x, y));
  await tester.pump();
}

void main() {
  testWidgets('a selected note card is live: a tap in it types where it lands, saved to the note', (
    tester,
  ) async {
    final s = await openCards(tester);
    final before = s.widget.document.doc;
    await select(tester, 100, 50);
    expect(s.board.editing, isNull);
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    expect((editor.widget.document as NoteDocument).path, VaultPath('Idea.md'));
    expect(editor.hasFocus, isFalse, reason: 'selected, not typed in yet');
    await tester.tapAt(at(tester, 30, 44)); // in the note's first line
    await tester.pump();
    await tester.pump();
    expect(s.board.editing, 'n', reason: 'a tap types');
    expect(editor.hasFocus, isTrue);
    await send(tester, editor, insert(editor, 'Big '));
    await tester.pump(const Duration(seconds: 1));
    expect(await sessionOf(tester).vault.readText(VaultPath('Idea.md')), contains('Big '));
    await tapDone(tester);
    await tester.pump();
    expect(s.board.editing, isNull);
    expect(find.byType(NoteEditor), findsOneWidget, reason: 'still selected: still live');
    await select(tester, 100, 330); // the board
    await tester.pump();
    expect(find.byType(NoteEditor), findsNothing);
    expect(identical(s.widget.document.doc, before), isTrue, reason: 'the canvas didn’t change');
    expect(s.widget.document.isInteracting, isFalse);
    await closeApp(tester);
  });

  testWidgets('Open shows a file card’s file, stacked on the board; a double tap opens a file not edited', (
    tester,
  ) async {
    await openCards(tester);
    await select(tester, 100, 50);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('canvas-open')));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current, NoteDestination(VaultPath('Idea.md')));
    // A phone has no tabs: the file stacks on the board, ‹ goes back to it (internal 1178, 1183).
    expect(workspaceOf(tester).tabs, hasLength(1));
    expect(workspaceOf(tester).activeTab.backList.first.destination, CanvasDestination(path));

    tabsOf(tester).goBack();
    await tester.pumpAndSettle();
    final s = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    s.viewport.set(1, const Offset(100, 100));
    await tester.pump();
    await doubleTap(tester, 100, 210);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current, FileDestination(VaultPath('Paper.pdf')));
    expect(workspaceOf(tester).tabs, hasLength(1));
    await closeApp(tester);
  });

  testWidgets('a selected web card is used in place, ← ↻ in its strip; file and web cards have a strip', (
    tester,
  ) async {
    final s = await openCards(tester);
    expect(find.byKey(const ValueKey('strip-n')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-w')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-t')), findsNothing);
    expect(find.byKey(const ValueKey('strip-reload-w')), findsNothing, reason: 'not selected: not live');
    final bar = tester.getRect(find.byKey(const Key('canvas-toolbar'))).bottom;
    await select(tester, 360, 50);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-open-browser')), findsOneWidget);
    expect(find.byKey(const Key('canvas-use-page')), findsNothing, reason: 'selecting is enough');
    expect(find.byKey(const ValueKey('strip-back-w')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-reload-w')), findsOneWidget);
    expect(s.board.editing, isNull);
    expect(s.widget.document.isInteracting, isFalse, reason: 'using a page changes nothing');
    expect(
      tester.getRect(find.byKey(const Key('canvas-toolbar'))).bottom,
      bar,
      reason: 'no note toolbar to rise over',
    );
    await tester.tap(find.byKey(const ValueKey('strip-reload-w')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.board.selection.nodes, {'w'}, reason: 'the strip\'s buttons are the page\'s');
    await select(tester, 100, 330);
    expect(find.byKey(const ValueKey('strip-reload-w')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the board keeps its place: back to its tab, it shows the same', (tester) async {
    final s = await openCards(tester);
    final size = tester.getSize(find.byType(CanvasBoard));
    s.viewport.set(2, const Offset(-150, 40));
    await tester.pump(const Duration(seconds: 1));
    final place = tabsOf(tester).viewOf(workspaceOf(tester).activeTab.current).board!;
    final middle = (size.center(Offset.zero) - const Offset(-150, 40)) / 2;
    expect((place.x, place.y, place.scale), (middle.dx, middle.dy, 2.0));

    // A note opened from the board (a phone goes back where a page came from, internal 1218).
    tabsOf(tester).open(NoteDestination(VaultPath('Other.md')), from: workspaceOf(tester).current);
    await tester.pumpAndSettle();
    tabsOf(tester).goBack();
    await tester.pumpAndSettle();
    final back = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    expect(back, isNot(same(s)), reason: 'a new board');
    expect((back.viewport.scale, back.viewport.offset), (2.0, const Offset(-150, 40)));
    await closeApp(tester);
  });

  test('a canvas place is kept in the view state’s JSON', () {
    const view = EditorViewState(board: (x: 12.5, y: -3, scale: 0.5));
    expect(view.toJson(), {
      'board': [12.5, -3.0, 0.5],
    });
    expect(EditorViewState.fromJson(view.toJson()), view);
    expect(
      EditorViewState.fromJson({
        'board': [1, 2, 0],
      }).board,
      isNull,
      reason: 'no zoom of 0',
    );
  });
}
