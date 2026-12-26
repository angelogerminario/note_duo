// Linux's primary selection: what the mouse selects in a note is it, a middle click pastes it.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import '../editor/inline_test.dart' show wordAt;
import '../editor/support.dart';

/// The runner's side of the channel: the primary selection it holds.
String? _primary;

void _answer(WidgetTester t) {
  const channel = MethodChannel('noteduo/pasteboard');
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'setPrimary') _primary = call.arguments as String;
    return call.method == 'primary' ? _primary : null;
  });
  addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
}

Future<void> _middleClick(WidgetTester t, Offset at) async {
  final g = await t.startGesture(at, kind: PointerDeviceKind.mouse, buttons: kMiddleMouseButton);
  await g.up();
  await t.pump();
  await t.pump();
}

void main() {
  editorTest('on Linux the mouse’s selection is pasted by a middle click', 'one two three', (t, h) async {
    _answer(t);
    _primary = null;
    final g = await t.startGesture(wordAt(t, 'one'), kind: PointerDeviceKind.mouse);
    await t.pump();
    await g.moveTo(wordAt(t, 'two'));
    await g.up();
    await t.pump(const Duration(milliseconds: 500));
    final s = h.editor.doc.selection;
    expect(_primary, 'one two three'.substring(s.start, s.end));

    // Selected here, pasted there: the selection stays in the text.
    _primary = 'X';
    await _middleClick(t, wordAt(t, 'three'));
    final text = h.document.doc.text;
    expect(text.replaceFirst('X', ''), 'one two three');
    expect(text.indexOf('X'), inInclusiveRange(8, 13));
    expect(h.document.doc.selection, TextSel.collapsed(text.indexOf('X') + 1));
    expect(h.editor.hasFocus, isTrue);
  }, platform: TargetPlatform.linux);

  editorTest(
    'nothing is pasted into a note that is only read',
    'one',
    (t, h) async {
      _answer(t);
      _primary = 'X';
      await _middleClick(t, wordAt(t, 'one'));
      expect(h.document.doc.text, 'one');
    },
    platform: TargetPlatform.linux,
    readOnly: true,
  );

  editorTest('elsewhere a middle click does nothing', 'one', (t, h) async {
    _answer(t);
    _primary = 'X';
    await _middleClick(t, wordAt(t, 'one'));
    expect(h.document.doc.text, 'one');
  }, platform: TargetPlatform.windows);
}
