// Adding on the board, on a fake vault: a double tap makes a text card and edits it in place
// (typed text saved while editing, one undo step, an empty new card dropped); a double tap on
// a text card edits it; the toolbar (a phone's ＋) adds text, a web card, a group around the selection and
// a note from the quick switcher.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../editor/support.dart' show insert, send;
import '../shell/support.dart';
import 'board_bar_test.dart' show tapDone;

final path = VaultPath('Plan.canvas');

final plan = jsonEncode({
  'nodes': [
    {'id': 'a', 'type': 'text', 'text': 'Alpha', 'x': 0, 'y': 0, 'width': 240, 'height': 100},
  ],
  'edges': <Object>[],
});

Future<CanvasBoardState> openPlan(WidgetTester tester) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'Plan.canvas': plan, 'Ideas.md': '# Ideas\n\nSome'}),
    alphaOpen(),
  );
  tabsOf(tester).open(CanvasDestination(path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, const Offset(100, 100));
  await tester.pump();
  return state;
}

Offset at(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + Offset(100 + x, 100 + y);

CanvasDoc docOf(CanvasBoardState s) => s.widget.document.doc!;

/// A phone's ＋ (the adds' page, internal 1187).
Future<void> openAdds(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('canvas-add-menu')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> doubleTapAt(WidgetTester tester, Offset p) async {
  await tester.tapAt(p);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(p);
  await tester.pump();
  await tester.pump(); // the editor takes the keyboard a frame later
}

Future<void> type(WidgetTester tester, String text) async {
  final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
  await send(tester, editor, insert(editor, text));
}

Future<CanvasDoc> saved(WidgetTester tester) async =>
    CanvasDoc.decode(await sessionOf(tester).vault.readText(path));

void main() {
  testWidgets('a double tap on the board makes a text card and edits it: one undo step', (tester) async {
    final s = await openPlan(tester);
    await doubleTapAt(tester, at(tester, 400, 300));
    expect(find.byType(NoteEditor), findsOneWidget);
    final id = s.board.editing!;
    final frame = docOf(s).node(id)!.frame;
    expect((frame.left, frame.top), (280.0, 240.0), reason: 'centered there, its corner on the grid');

    await type(tester, 'Hello');
    expect(docOf(s).node(id)!.text, 'Hello');
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).node(id)?.text, 'Hello', reason: 'saved while still editing');

    await tapDone(tester);
    await tester.pump();
    expect(find.byType(NoteEditor), findsNothing);
    expect(find.textContaining('Hello', findRichText: true), findsOneWidget);
    // The card stays selected: a phone's Undo is at the end of the selection's page (internal 1202).
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-selection-back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('canvas-undo')));
    await tester.pump(const Duration(seconds: 1));
    expect(docOf(s).node(id), isNull, reason: 'adding and typing are one step');
    expect((await saved(tester)).node(id), isNull);
    await closeApp(tester);
  });

  testWidgets('a new card left empty is dropped; esc ends editing', (tester) async {
    final s = await openPlan(tester);
    await doubleTapAt(tester, at(tester, 400, 300));
    expect(s.board.editing, isNotNull);
    await simulateKeyDownEvent(LogicalKeyboardKey.escape);
    await simulateKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(s.board.editing, isNull);
    expect(docOf(s).nodes, hasLength(1));
    expect(s.widget.document.canUndo, isFalse, reason: 'nothing happened');
    await closeApp(tester);
  });

  testWidgets('a double tap on a text card edits its text; a tap on the board ends it', (tester) async {
    final s = await openPlan(tester);
    await doubleTapAt(tester, at(tester, 40, 40));
    expect(s.board.editing, 'a');
    await type(tester, ' and more');
    await tester.tapAt(at(tester, 300, 200));
    await tester.pump();
    expect(s.board.editing, isNull);
    expect(docOf(s).node('a')!.text, 'Alpha and more');
    await tester.pump(const Duration(milliseconds: 400)); // no double tap with what follows
    await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await simulateKeyDownEvent(LogicalKeyboardKey.keyZ);
    await simulateKeyUpEvent(LogicalKeyboardKey.keyZ);
    await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(docOf(s).node('a')!.text, 'Alpha');
    await closeApp(tester);
  });

  testWidgets('the toolbar adds a text card, a web card, a note; the selection’s page a group', (
    tester,
  ) async {
    final s = await openPlan(tester);
    await openAdds(tester);
    await tester.tap(find.byKey(const Key('canvas-add-text')));
    await tester.pump();
    await tester.pump();
    expect(s.board.editing, isNotNull);
    await type(tester, 'From the toolbar');
    await tapDone(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // The new card stays selected: the toolbar shows its page until nothing is.
    expect(find.byKey(const Key('canvas-add-link')), findsNothing);
    await tester.tap(find.byKey(const Key('canvas-selection-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await openAdds(tester);
    await tester.tap(find.byKey(const Key('canvas-add-link')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('link-field')), 'obsidian.md/canvas');
    await tester.pump();
    await tester.tap(find.byKey(const Key('link-confirm')));
    await tester.pumpAndSettle();
    final link = docOf(s).nodes.last;
    expect(link.content, isA<LinkContent>().having((c) => c.url, 'url', 'https://obsidian.md/canvas'));

    s.board.selection = const CanvasSelection(nodes: {'a'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('canvas-group'))); // the selection's page
    await tester.pump();
    final group = docOf(s).nodes.first;
    expect(group.isGroup, isTrue);
    expect((group.frame.left, group.frame.top, group.frame.width), (-20.0, -20.0, 280.0));

    s.board.clear();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await openAdds(tester);
    await tester.tap(find.byKey(const Key('canvas-add-note')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ideas').last);
    await tester.pumpAndSettle();
    expect(docOf(s).nodes.last.content, isA<FileContent>().having((c) => c.path, 'path', 'Ideas.md'));
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).nodes, hasLength(5));
    await closeApp(tester);
  });
}
