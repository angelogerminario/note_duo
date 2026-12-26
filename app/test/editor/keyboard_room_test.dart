// The keyboard never hides the caret (a line at the end of a note went under the keyboard):
// the note gets room below its end while the keyboard is up, so its last lines rise above
// the keyboard and its toolbar.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import 'support.dart';

final note = [for (var i = 1; i <= 30; i++) 'Line $i'].join('\n\n');

/// An iPhone's screen (393 × 852 points) and its keyboard's height.
const screen = Size(393, 852);
const keyboardHeight = 336.0;

Future<void> phone(WidgetTester t) async {
  t.view
    ..devicePixelRatio = 3
    ..physicalSize = screen * 3;
  addTearDown(t.view.reset);
  await t.pump();
}

Future<void> keyboard(WidgetTester t, {required bool up}) async {
  t.view.viewInsets = FakeViewPadding(bottom: up ? keyboardHeight * 3 : 0);
  await t.pump();
  await t.pump();
}

void main() {
  editorTest('the last line of a note rises above the keyboard', note, platform: TargetPlatform.iOS, (
    t,
    h,
  ) async {
    await phone(t);
    final e = h.editor;
    final scrolled = h.scroll.position.maxScrollExtent;
    h.scroll.jumpTo(scrolled);
    await t.pump();
    final last = note.length - 2;
    await caretAt(t, e, last);
    await keyboard(t, up: true);
    final covered = screen.height - keyboardHeight - PhoneToolbar.height - PhoneToolbar.lift;
    expect(e.caretRect(last)!.bottom, lessThan(covered), reason: 'above the keyboard and its toolbar');
    expect(h.scroll.position.maxScrollExtent, greaterThan(scrolled), reason: 'room below the note');

    await keyboard(t, up: false);
    expect(h.scroll.position.maxScrollExtent, scrolled, reason: 'the room goes with the keyboard');
  });

  editorTest('a line in the middle of a long note too', note, platform: TargetPlatform.iOS, (t, h) async {
    await phone(t);
    final e = h.editor;
    final line = note.indexOf('Line 12');
    await caretAt(t, e, line);
    expect(
      e.caretRect(line)!.bottom,
      greaterThan(screen.height - keyboardHeight),
      reason: 'under it at first',
    );
    await keyboard(t, up: true);
    expect(
      e.caretRect(line)!.bottom,
      lessThan(screen.height - keyboardHeight - PhoneToolbar.height - PhoneToolbar.lift),
    );
  });
}
