// The editor's commands without a screen (EditorController, internal 1261): a fake view
// gives where the lines are; the controller edits the text, keeps undo and moves the caret.
import 'dart:ui' show Offset, Rect, VoidCallback;

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/text_buffer.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/editor_controller.dart';
import 'package:note_duo/editor/view/table_view.dart';
import 'package:obsidian_md/obsidian_md.dart' show BlockType, InlineStyle, ToggleInline, TurnInto;

void main() {
  test('commands edit the text through the rules and keep the undo history', () {
    final view = _View('hello world');
    final c = EditorController(view);
    c.select(const TextSel(6, 11));
    expect(c.runCommand(const ToggleInline(InlineStyle.bold)), isTrue);
    expect(c.doc.text, 'hello **world**');
    expect(view.edits, 1, reason: 'the view hears of the edit');
    c.undo();
    expect(c.doc.text, 'hello world');
    c.redo();
    expect(c.doc.text, 'hello **world**');
  });

  test('a delete key removes the selection, else up to where the key reaches', () {
    final c = EditorController(_View('abc'));
    c.select(const TextSel.collapsed(3));
    c.deleteSelectionOr((head) => head - 1, forward: false);
    expect(c.doc.text, 'ab');
    c.select(const TextSel(0, 2));
    c.replaceSelection('xy');
    expect(c.doc.text, 'xy');
    expect(c.doc.selection, const TextSel.collapsed(2));
  });

  test('a note that can’t be edited refuses every command', () {
    final view = _View('text', canEdit: false);
    final c = EditorController(view);
    c.select(const TextSel(0, 4));
    expect(c.runCommand(const ToggleInline(InlineStyle.bold)), isFalse);
    c.replaceSelection('');
    expect(c.doc.text, 'text');
    expect(view.edits, 0);
  });

  test('nothing formats a code block; only its own menu turns it into something else', () {
    final view = _View('```\ncode\n```');
    final c = EditorController(view);
    c.select(const TextSel(4, 8));
    expect(c.runCommand(const ToggleInline(InlineStyle.bold)), isFalse);
    expect(c.runCommand(const TurnInto(BlockType.heading(1))), isFalse);
    expect(c.doc.text, '```\ncode\n```');
    expect(c.runCommand(const TurnInto(BlockType.paragraph), ofBlock: true), isTrue);
    expect(c.doc.text, 'code');
  });

  test('↓ goes to the line under the caret at the same x, and keeps that x', () {
    // Three lines of 20 points; every character 10 wide.
    final view = _View('abcd\nab\nabcd');
    final c = EditorController(view);
    c.select(const TextSel.collapsed(3)); // after "abc" on the first line
    c.moveVertically(true, extend: false);
    expect(c.doc.selection, const TextSel.collapsed(7), reason: 'the short line’s end');
    expect(view.keptGoal, isTrue);
    c.moveVertically(true, extend: false);
    expect(c.doc.selection, const TextSel.collapsed(11), reason: 'back at the first x');
    c.forgetGoal();
    c.moveVertically(false, extend: true);
    expect(c.doc.selection, const TextSel(11, 7));
  });

  test('⌃T swaps the letters around the caret, the last two at the end', () {
    final c = EditorController(_View('ab👍c'))..select(const TextSel.collapsed(2));
    c.transpose();
    expect((c.doc.text, c.doc.selection), ('a👍bc', const TextSel.collapsed(4)));
    c
      ..select(const TextSel.collapsed(5))
      ..transpose();
    expect(c.doc.text, 'a👍cb');
    c
      ..select(const TextSel.collapsed(0))
      ..transpose();
    expect(c.doc.text, 'a👍cb', reason: 'nothing before it');
  });
}

/// A note drawn as plain lines: 20 points each, every character 10 wide.
class _View implements EditorView {
  _View(String text, {this.canEdit = true}) : document = _Buffer(text, canEdit);

  @override
  final TextBuffer document;
  @override
  final bool canEdit;
  int edits = 0;
  bool keptGoal = false;

  List<String> get _lines => document.doc.text.split('\n');

  @override
  bool get hasFocus => true;

  @override
  Rect? caretRect(int offset) {
    var start = 0;
    for (final (row, line) in _lines.indexed) {
      if (offset <= start + line.length) return Rect.fromLTWH((offset - start) * 10.0, row * 20.0, 1, 20);
      start += line.length + 1;
    }
    return null;
  }

  @override
  int? offsetAtGlobal(Offset global) {
    final row = global.dy ~/ 20;
    if (global.dy < 0 || row >= _lines.length) return null;
    var start = 0;
    for (final line in _lines.take(row)) {
      start += line.length + 1;
    }
    return start + (global.dx / 10).round().clamp(0, _lines[row].length);
  }

  @override
  (int, int)? laidLine(int offset) => null;

  @override
  bool scrollPage(bool forward, {bool smooth = false}) => false;

  @override
  void scrollToEdge(bool forward) {}

  @override
  void afterLayout(VoidCallback f) => f();

  @override
  TableViewState? tableView(int id) => null;

  @override
  Rect? blockBounds(int id) => null;

  @override
  void select(TextSel selection, {bool pin = false, bool keepGoal = false, bool reveal = true}) {
    keptGoal = keepGoal;
    document.select(selection);
  }

  @override
  void edited() => edits++;

  @override
  Future<void> paste() async {}
}

class _Buffer extends TextBuffer {
  _Buffer(String text, this.canEdit) : super(text: text);

  @override
  final bool canEdit;

  @override
  void edited() {}
}
