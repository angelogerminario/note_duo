// Android's selection (internal 1353): a long press selects the word, its drag extends it, the
// handles show, and the app's own menu has the edit menu's items.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import '../canvas/board_bar_test.dart' show FakeClipboard;
import 'inline_test.dart' show wordAt;
import 'support.dart';

const note = 'Intro\n\nSee the other words here.\n';

/// The menu measures itself the frame after it is asked for and blooms from the next.
Future<void> menuFrames(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  final other = TextSel(note.indexOf('other'), note.indexOf('other') + 'other'.length);

  editorTest('a long press selects the word; the menu copies it', note, platform: TargetPlatform.android, (
    t,
    h,
  ) async {
    final clipboard = FakeClipboard(t);
    await t.longPressAt(wordAt(t, 'other'));
    await menuFrames(t);
    final e = h.editor;
    expect(e.doc.selection, other);
    expect(e.chrome.handlesVisible, isTrue);
    for (final item in ['Cut', 'Copy', 'Paste', 'Select All']) {
      expect(find.text(item), findsOneWidget, reason: item);
    }
    await t.tap(find.text('Copy'));
    await t.pump(const Duration(milliseconds: 300));
    expect(clipboard.text, 'other');
    expect(e.doc.text, note);
  });

  editorTest('the long press’s drag extends the word', note, platform: TargetPlatform.android, (t, h) async {
    final press = await t.startGesture(wordAt(t, 'other'));
    await t.pump(const Duration(milliseconds: 600));
    await press.moveTo(wordAt(t, 'here'));
    await t.pump();
    await press.up();
    await menuFrames(t);
    final s = h.editor.doc.selection;
    expect(s.start, other.start);
    expect(s.end, inInclusiveRange(note.indexOf('here'), note.indexOf('here') + 4));
  });

  editorTest('Cut takes the word out', note, platform: TargetPlatform.android, (t, h) async {
    final clipboard = FakeClipboard(t);
    await t.longPressAt(wordAt(t, 'other'));
    await menuFrames(t);
    await t.tap(find.text('Cut'));
    await t.pump(const Duration(milliseconds: 300));
    expect(clipboard.text, 'other');
    expect(h.editor.doc.text, 'Intro\n\nSee the  words here.\n');
  });

  editorTest('on the iPhone a long press still puts the caret', note, platform: TargetPlatform.iOS, (
    t,
    h,
  ) async {
    await t.longPressAt(wordAt(t, 'other'));
    await t.pump();
    expect(h.editor.doc.selection.isCollapsed, isTrue);
  });
}
