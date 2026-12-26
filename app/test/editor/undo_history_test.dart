import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/model/undo_history.dart';

DocChange insertAt(int from, String text) =>
    DocChange(from, '', text, TextSel.collapsed(from), TextSel.collapsed(from + text.length));

DocChange deleteBefore(int at) =>
    DocChange(at - 1, 'x', '', TextSel.collapsed(at), TextSel.collapsed(at - 1));

void main() {
  final t0 = DateTime(2026, 11, 23, 10);
  Duration ms(int n) => Duration(milliseconds: n);

  test('typing joins one group until a pause', () {
    final h = UndoHistory();
    h.record(insertAt(0, 'a'), typing: true, now: t0);
    h.record(insertAt(1, 'b'), typing: true, now: t0.add(ms(200)));
    h.record(insertAt(2, 'c'), typing: true, now: t0.add(ms(400)));
    h.record(insertAt(3, 'd'), typing: true, now: t0.add(ms(1600)));
    expect(h.popUndo()!.changes, hasLength(1));
    expect(h.popUndo()!.changes, hasLength(3));
    expect(h.canUndo, isFalse);
  });

  test('typing and deleting at the caret join; a jump or a command breaks the group', () {
    final h = UndoHistory();
    h.record(insertAt(0, 'ab'), typing: true, now: t0);
    h.record(deleteBefore(2), typing: true, now: t0);
    h.breakGroup();
    h.record(insertAt(1, 'c'), typing: true, now: t0);
    h.record(insertAt(2, '\n- '), typing: false, now: t0);
    h.record(insertAt(5, 'd'), typing: true, now: t0);
    expect(h.popUndo()!.changes, hasLength(1), reason: 'typing after a command starts anew');
    expect(h.popUndo()!.typing, isFalse, reason: 'the command alone');
    expect(h.popUndo()!.changes, hasLength(1), reason: 'after the jump');
    expect(h.popUndo()!.changes, hasLength(2));
  });

  test('typing elsewhere starts a new group', () {
    final h = UndoHistory();
    h.record(insertAt(0, 'a'), typing: true, now: t0);
    h.record(insertAt(10, 'b'), typing: true, now: t0);
    expect(h.popUndo()!.changes.single.from, 10);
  });

  test('redo after undo; a new change clears redo', () {
    final h = UndoHistory();
    h.record(insertAt(0, 'a'), typing: false, now: t0);
    final g = h.popUndo()!;
    expect(h.canRedo, isTrue);
    expect(h.popRedo(), same(g));
    h.popUndo();
    h.record(insertAt(0, 'z'), typing: false, now: t0);
    expect(h.canRedo, isFalse);
  });

  test('the stack keeps the last [limit] groups', () {
    final h = UndoHistory(limit: 3);
    for (var i = 0; i < 5; i++) {
      h.record(insertAt(i, 'x'), typing: false, now: t0);
    }
    var n = 0;
    while (h.popUndo() != null) {
      n++;
    }
    expect(n, 3);
  });

  test('clear forgets both stacks', () {
    final h = UndoHistory()..record(insertAt(0, 'a'), typing: false, now: t0);
    h.popUndo();
    h.record(insertAt(0, 'b'), typing: false, now: t0);
    h.clear();
    expect(h.canUndo || h.canRedo, isFalse);
  });
}
