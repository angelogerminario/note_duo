// The selection's buttons, the board's menu and the keys, on a fake vault: color, duplicate (bar
// and ⌘D), nudges, order, copy/cut/paste (cards, or text from elsewhere), an arrow's
// direction and label, align, a group named when made and renamed; a right click or a long
// press on the board opens its menu.
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/design/design.dart' show MenuAction;
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

final path = VaultPath('Map.canvas');

Map<String, Object> card(String id, int x, int y, int w, int h) => {
  'id': id,
  'type': 'text',
  'text': id,
  'x': x,
  'y': y,
  'width': w,
  'height': h,
};

final map = jsonEncode({
  'nodes': [card('a', 0, 0, 200, 80), card('b', 300, 0, 120, 80), card('c', 0, 240, 160, 80)],
  'edges': [
    {'id': 'e', 'fromNode': 'a', 'fromSide': 'right', 'toNode': 'b', 'toSide': 'left'},
  ],
});

Future<CanvasBoardState> openMap(WidgetTester tester, {Size size = const Size(590, 1200)}) async {
  await pumpNoteDuo(tester, await hostWith({'Map.canvas': map}), alphaOpen(), size: size);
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

/// Done, once the bar has lifted over the note's toolbar (a card being edited).
Future<void> tapDone(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(find.byKey(const Key('canvas-done')));
}

Future<void> choose(WidgetTester tester, String button, String item) async {
  await tester.tap(find.byKey(Key(button)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400)); // a popover never settles
  await tester.tap(find.byKey(Key(item)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> key(LogicalKeyboardKey k, {bool meta = false, bool shift = false}) async {
  if (meta) await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
  if (shift) await simulateKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await simulateKeyDownEvent(k);
  await simulateKeyUpEvent(k);
  if (shift) await simulateKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (meta) await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
}

Future<void> select(WidgetTester tester, double x, double y) async {
  await tester.pump(const Duration(milliseconds: 400)); // not a double tap with a tap before
  await tester.tapAt(at(tester, x, y));
  await tester.pump();
}

/// A clipboard the test can read and set ([text]).
class FakeClipboard {
  FakeClipboard(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') text = (call.arguments as Map)['text'] as String?;
      if (call.method == 'Clipboard.getData') return text == null ? null : {'text': text};
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  String? text;
}

void main() {
  testWidgets('the bar colors the selection, one undo step', (tester) async {
    final s = await openMap(tester);
    await select(tester, 100, 40);
    await choose(tester, 'canvas-color', 'color-1');
    await tester.tap(find.byKey(const Key('canvas-color')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    bool checked(String key) => tester.widget<MenuAction>(find.byKey(Key(key))).checked;
    expect((checked('color-1'), checked('color-2'), checked('color-none')), (true, false, false));
    await tester.tapAt(const Offset(5, 5)); // outside: only closes the menu
    await tester.pump(const Duration(milliseconds: 400));
    expect(docOf(s).node('a')!.color, CanvasColor.preset(1));
    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(docOf(s).node('a')!.color, isNull);
  });

  testWidgets('duplicate (⌘D and the bar), nudge with the arrow keys, send to back', (tester) async {
    final s = await openMap(tester);
    await select(tester, 100, 40);
    await key(LogicalKeyboardKey.keyD, meta: true);
    await tester.pump();
    final copy = s.board.selection.nodes.single;
    expect(copy, isNot('a'));
    expect(docOf(s).node(copy)!.frame, const CanvasRect(20, 20, 200, 80));
    await key(LogicalKeyboardKey.arrowRight);
    await key(LogicalKeyboardKey.arrowDown, shift: true);
    await tester.pump();
    expect(docOf(s).node(copy)!.frame, const CanvasRect(21, 40, 200, 80));
    await choose(tester, 'canvas-more', 'more-back');
    expect(docOf(s).nodes.first.id, copy);
    await choose(tester, 'canvas-more', 'more-duplicate');
    expect(docOf(s).nodes.length, 5);
  });

  testWidgets('copy and paste cards; cut; text from elsewhere pastes as a card', (tester) async {
    final clipboard = FakeClipboard(tester);
    final s = await openMap(tester);
    await select(tester, 100, 40);
    await key(LogicalKeyboardKey.keyC, meta: true);
    await tester.pump();
    expect(clipboard.text, 'a');
    await key(LogicalKeyboardKey.keyV, meta: true);
    await tester.pump();
    await tester.pump();
    final pasted = docOf(s).node(s.board.selection.nodes.single)!;
    expect((pasted.text, pasted.frame.left, pasted.frame.top), ('a', 20.0, 20.0));

    await key(LogicalKeyboardKey.keyX, meta: true);
    await tester.pump();
    await tester.pump();
    expect(docOf(s).node(pasted.id), isNull);

    clipboard.text = 'obsidian.md';
    await key(LogicalKeyboardKey.keyV, meta: true);
    await tester.pump();
    await tester.pump();
    expect(docOf(s).node(s.board.selection.nodes.single)!.content, const LinkContent('https://obsidian.md'));
  });

  testWidgets('an arrow’s direction and label from the bar', (tester) async {
    final s = await openMap(tester);
    await select(tester, 250, 40);
    expect(s.board.selection, CanvasSelection(edges: {'e'}));
    await choose(tester, 'canvas-direction', 'direction-both');
    expect(docOf(s).edge('e')!.direction, CanvasEdgeDirection.both);
    await tester.tap(find.byKey(const Key('canvas-label')));
    await tester.pump();
    expect(s.board.labelEditing, (id: 'e', group: false));
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });

  testWidgets('align the selected cards', (tester) async {
    final s = await openMap(tester);
    s.board.selection = CanvasSelection(nodes: {'a', 'c'});
    await tester.pump();
    await choose(tester, 'canvas-align', 'align-right');
    expect(docOf(s).node('c')!.frame.right, 200);
  });

  testWidgets('a group is named when it is made, and renamed from the bar', (tester) async {
    final s = await openMap(tester);
    await select(tester, 100, 40);
    await tester.pump(const Duration(milliseconds: 600)); // the selection's page
    await tester.tap(find.byKey(const Key('canvas-group')));
    await tester.pump();
    await tester.pump();
    final group = s.board.labelEditing!;
    expect(group.group, isTrue);
    await tester.enterText(find.byKey(const Key('canvas-label-field')), 'Plans');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(docOf(s).node(group.id)!.content, const GroupContent(label: 'Plans'));
    expect(s.board.selection, CanvasSelection(nodes: {group.id}));
    await tester.tap(find.byKey(const Key('canvas-rename')));
    await tester.pump();
    expect(s.board.labelEditing, group);
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });

  testWidgets('the board’s menu: a right click or a long press on the empty board', (tester) async {
    final s = await openMap(tester);
    await tester.tapAt(at(tester, 300, 200), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('board-menu-text')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // the menu closes
    expect(find.byType(NoteEditor), findsOneWidget);
    final made = docOf(s).node(s.board.editing!)!.frame;
    expect(made.center.distanceTo(const CanvasPoint(300, 200)), lessThan(20));
    await tapDone(tester);
    await tester.pump();

    s.viewport.set(1, const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 400));
    final press = await tester.startGesture(at(tester, 300, 200));
    await tester.pump(const Duration(milliseconds: 600));
    await press.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('board-menu-paste')), findsOneWidget);
  });
}
