// The board's commands without a screen (BoardController, internal 1261): a canvas in a
// vault in memory, a fake view that records what the commands ask of the board's widget.
import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show EdgeInsets;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_controller.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_clipboard.dart';
import 'package:note_duo/canvas/document/canvas_document.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/surface/board_viewport.dart';
import 'package:vault/vault.dart';

final path = VaultPath('Boards/Plan.canvas');

Map<String, Object?> card(String id, double x) => {
  'id': id,
  'type': 'text',
  'text': id,
  'x': x,
  'y': 0,
  'width': 200,
  'height': 100,
};

void main() {
  late _View view;
  late BoardController c;

  setUp(() async {
    view = await _View.open(
      jsonEncode({
        'nodes': [card('a', 0), card('b', 300)],
        'edges': <Object>[],
      }),
    );
    c = BoardController(view);
  });

  tearDown(() => view.document.dispose());

  test('delete takes the selection away as one undo step, the board done editing first', () {
    view.board.selection = CanvasSelection(nodes: {'a'});
    c.delete();
    expect(view.document.doc!.nodes.map((n) => n.id), ['b']);
    expect(view.board.selection.isEmpty, isTrue);
    expect(view.calls, ['endEditing', 'focusBoard']);
    view.document.undo();
    expect(view.document.doc!.nodes.map((n) => n.id), ['a', 'b']);
  });

  test('a group goes around the selection and its name is typed at once', () {
    view.board.selection = CanvasSelection(nodes: {'a', 'b'});
    c.group();
    final group = view.document.doc!.nodes.singleWhere((n) => n.isGroup);
    expect(view.board.selection.nodes, {group.id});
    expect(view.calls.last, 'editLabel ${group.id}');
  });

  test('duplicate copies a grid step away and selects the copies; nudge moves by points', () {
    view.board.selection = CanvasSelection(nodes: {'a'});
    c.duplicate();
    final copy = view.board.selection.nodes.single;
    expect(copy, isNot('a'));
    final frame = view.document.doc!.node(copy)!.frame;
    expect((frame.left, frame.top), (CanvasMetrics.grid, CanvasMetrics.grid));
    c.nudge(1, 0);
    expect(view.document.doc!.node(copy)!.frame.left, CanvasMetrics.grid + 1);
  });

  test('Esc ends editing, then selects none, then goes back to the Select tool', () {
    view.board
      ..tool = CanvasTool.lasso
      ..selection = CanvasSelection(nodes: {'a'});
    c.escape();
    expect(view.board.selection.isEmpty, isTrue);
    expect(view.board.tool, CanvasTool.lasso);
    c.escape();
    expect(view.board.tool, CanvasTool.select);
    c.selectTool(CanvasTool.pen);
    expect(view.calls, ['endEditing', 'focusBoard'], reason: 'a drawing tool ends editing');
  });

  test('zoom to fit shows every card', () {
    c.zoomToFit();
    final seen = view.viewport.visibleWorld(view.boardSize);
    expect(seen.left, lessThanOrEqualTo(0));
    expect(seen.right, greaterThanOrEqualTo(500));
    expect(view.viewport.toScreen(Offset.zero).dy, greaterThanOrEqualTo(100), reason: 'under the title');
  });
}

class _View implements BoardView {
  _View(this.document);

  static Future<_View> open(String text) async {
    final fs = MemoryFileSystem();
    await fs.createFolder('Boards');
    await fs.write(path.toString(), utf8.encode(text));
    final vault = Vault(fs, pollInterval: const Duration(hours: 1));
    return _View(CanvasDocument(vault: vault, path: path, text: text, doc: await decodeCanvasText(text)));
  }

  @override
  final CanvasDocument document;
  @override
  final board = BoardState();
  @override
  final viewport = BoardViewport();
  @override
  ({double scale, Offset offset})? pageAcross() => null;
  @override
  final clipboard = CanvasClipboard();
  @override
  Size get boardSize => const Size(800, 600);
  @override
  EdgeInsets get fitRoom => const EdgeInsets.fromLTRB(16, 100, 16, 80);
  @override
  void showView(({double scale, Offset offset}) view) => viewport.set(view.scale, view.offset);
  @override
  bool get mounted => true;

  final calls = <String>[];

  @override
  void endEditing() => calls.add('endEditing');
  @override
  void focusBoard() => calls.add('focusBoard');
  @override
  void edit(String id) => calls.add('edit $id');
  @override
  void newText(CanvasPoint at) => calls.add('newText');
  @override
  void editLabel(LabelTarget target) => calls.add('editLabel ${target.id}');
}
