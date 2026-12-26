// Cards' title strips, on a fake vault: what a strip says, its size on the screen at any zoom (up
// to a third of the card), its ↗ opening a note in a new tab on the board and while the note is
// edited, and a named group's strip selecting the group.
import 'dart:convert';

import 'package:flutter/widgets.dart' show Key, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/cards/card_strip.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show tapDone;

Map<String, Object> node(String id, String type, Map<String, Object> more, int x, int y, [int h = 100]) => {
  'id': id,
  'type': type,
  ...more,
  'x': x,
  'y': y,
  'width': 200,
  'height': h,
};

final board = jsonEncode({
  'nodes': [
    node('g', 'group', {'label': 'Plans'}, -40, 300, 200),
    node('n', 'file', {'file': 'Idea.md'}, 0, 0),
    node('w', 'link', {'url': 'https://obsidian.md/help'}, 260, 0),
    node('t', 'text', {'text': 'Text'}, 260, 160),
  ],
  'edges': <Object>[],
});

Future<CanvasBoardState> openBoard(WidgetTester tester, [double scale = 1]) async {
  await pumpNoteDuo(tester, await hostWith({'Strips.canvas': board, 'Idea.md': 'An idea\n'}), alphaOpen());
  tabsOf(tester).open(CanvasDestination(VaultPath('Strips.canvas')));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(scale, const Offset(100, 100));
  await tester.pump();
  return state;
}

/// A point of the canvas on the screen, at [scale].
Offset at(WidgetTester tester, double x, double y, [double scale = 1]) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + Offset(100 + x * scale, 100 + y * scale);

void main() {
  test('a strip says a note’s name, a file’s, a web page’s host, a group’s name', () {
    CanvasNode n(CanvasContent content) =>
        CanvasNode(id: 'x', frame: const CanvasRect(0, 0, 200, 100), content: content);
    expect(stripTitleOf(n(const FileContent('Notes/Idea.md')))?.title, 'Idea');
    expect(stripTitleOf(n(const FileContent('Idea.md', subpath: '#Plan')))?.title, 'Idea#Plan');
    expect(stripTitleOf(n(const FileContent('Paper.pdf')))?.title, 'Paper.pdf');
    expect(stripTitleOf(n(const LinkContent('https://obsidian.md/help'))), (
      icon: stripTitleOf(n(const LinkContent('https://a.b')))!.icon,
      title: 'obsidian.md',
      opens: true,
    ));
    expect(stripTitleOf(n(const LinkContent('not a page')))?.opens, isFalse);
    expect(stripTitleOf(n(const GroupContent(label: 'Plans'))), (icon: null, title: 'Plans', opens: false));
    expect(stripTitleOf(n(const GroupContent())), isNull);
    expect(stripTitleOf(n(const GroupContent(label: ''))), isNull);
    expect(stripTitleOf(n(const TextContent('Text'))), isNull);
    final open = StripGeometry.openButton(n(const FileContent('Idea.md')), 2)!;
    expect((open.left, open.top, open.width), (186.0, 0.0, 14.0), reason: '28 on the screen at 200 %');
    expect(StripGeometry.openButton(n(const GroupContent(label: 'Plans')), 1), isNull);
  });

  testWidgets('file, web and named group strips; none on text cards', (tester) async {
    await openBoard(tester);
    for (final id in ['n', 'w', 'g']) {
      expect(find.byKey(ValueKey('strip-$id')), findsOneWidget, reason: id);
    }
    expect(find.byKey(const ValueKey('strip-t')), findsNothing);
    expect(find.text('Idea'), findsOneWidget);
    expect(find.text('obsidian.md'), findsOneWidget);
    expect(find.text('Plans'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a strip is 28 points on the screen at any zoom, up to a third of the card', (tester) async {
    await openBoard(tester, 2);
    expect(tester.getRect(find.byKey(const ValueKey('strip-n'))).height, moreOrLessEquals(28));
    tester.state<CanvasBoardState>(find.byType(CanvasBoard)).viewport.set(0.5, const Offset(100, 100));
    await tester.pump();
    expect(
      tester.getRect(find.byKey(const ValueKey('strip-n'))).height,
      moreOrLessEquals(100 / 3 * 0.5),
      reason: 'a third of the card',
    );
    await closeApp(tester);
  });

  testWidgets('the ↗ opens a note on the board’s stack; the rest of the strip selects', (tester) async {
    final s = await openBoard(tester);
    await tester.tapAt(at(tester, 60, 14));
    await tester.pump();
    expect(s.board.selection, CanvasSelection(nodes: {'n'}), reason: 'the strip is part of the card');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(at(tester, 190, 10));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current, NoteDestination(VaultPath('Idea.md')));
    // Stacked on the board: a phone has no tabs (internal 1178, 1183).
    expect(workspaceOf(tester).tabs, hasLength(1));
    expect(workspaceOf(tester).activeTab.canGoBack, isTrue);
    tabsOf(tester).goBack();
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets('a note being edited keeps its strip, its ↗ a button', (tester) async {
    final s = await openBoard(tester);
    await tester.tapAt(at(tester, 100, 60));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at(tester, 100, 60));
    await tester.pump();
    await tester.pump();
    expect(s.board.editing, 'n');
    await tester.tap(find.byKey(const ValueKey('strip-open-n')));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current, NoteDestination(VaultPath('Idea.md')));
    expect(workspaceOf(tester).tabs, hasLength(1), reason: 'stacked on the board: a phone has no tabs');
    await closeApp(tester);
  });

  testWidgets('a group’s name is over its frame: a card at the group’s top stays free', (tester) async {
    final s = await openBoard(tester);
    final strip = tester.getRect(find.byKey(const ValueKey('strip-g')));
    expect(strip.bottom, moreOrLessEquals(at(tester, 0, 300).dy), reason: 'it ends where the group starts');
    expect(s.widget.document.doc!.node('g')!.frame.top, 300, reason: 'the file’s frame is as it was');
    await tester.tapAt(at(tester, 40, 340));
    await tester.pump();
    expect(s.board.selection, CanvasSelection.none, reason: 'the group’s inside');
    await tester.pump(const Duration(milliseconds: 600));
    // Its box with the name in it is what is selected and resized: the top corners are the name's.
    await tester.tapAt(at(tester, 40, 286));
    await tester.pump(const Duration(milliseconds: 600));
    expect(s.board.selection, CanvasSelection(nodes: {'g'}));
    await tester.dragFrom(at(tester, -40, 272), const Offset(0, -50));
    await tester.pump();
    final frame = s.widget.document.doc!.node('g')!.frame;
    expect(frame.top, lessThan(300));
    expect(frame.bottom, 500, reason: 'the other side stays');
    await tester.pump(const Duration(milliseconds: 600));
    await closeApp(tester);
  });

  testWidgets('a group’s strip selects the group, a tap inside it doesn’t', (tester) async {
    final s = await openBoard(tester);
    await tester.tapAt(at(tester, 40, 286));
    await tester.pump();
    expect(s.board.selection, CanvasSelection(nodes: {'g'}));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(at(tester, 60, 420));
    await tester.pump();
    expect(s.board.selection, CanvasSelection.none);
    await tester.pump(const Duration(milliseconds: 600));
    await closeApp(tester);
  });

  testWidgets('a group is renamed over its strip', (tester) async {
    final s = await openBoard(tester);
    await tester.tapAt(at(tester, 40, 286));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('canvas-rename')));
    await tester.pump();
    final field = tester.getRect(find.byKey(const Key('canvas-label-field')));
    final strip = tester.getRect(find.byKey(const ValueKey('strip-g')));
    expect(field.center.dy, moreOrLessEquals(strip.center.dy, epsilon: 3));
    expect(field.left, strip.left);
    expect(s.board.labelEditing, (id: 'g', group: true));
    await tapDone(tester);
    await closeApp(tester);
  });
}
