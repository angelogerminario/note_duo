// The editing toolbar on iOS (with `--dart-define=SHOTS=true`, a picture of each: `SHOT:<name>`): on
// the iPhone the pill over the keyboard and each door's row, on the iPad the strip across the note
// and its menus; one picture of each halfway. A note in memory (mock text only), in the widget tests'
// harness.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import '../../test/editor/support.dart';
import '../support.dart';

const note = '# Plan\n\nSome **words** to format, a [[Link]] and a #tag.\n\n- one\n- two\n';

Finder _button(String label) => find.byKey(ValueKey('toolbar $label'));

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _press(WidgetTester t, String label) async {
  await t.tap(_button(label));
  await _settle(t);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  editorTest('the toolbar’s pages, one after the other', note, (t, h) async {
    await t.tap(find.textContaining('to format', findRichText: true));
    await _settle(t);
    h.editor.select(TextSel(note.indexOf('Some'), note.indexOf('Some') + 4));
    await _settle(t);
    await shot(t, 'toolbar-strip');
    final wide = find.byType(NoteStrip).evaluate().isNotEmpty;
    expect(find.byType(PhoneToolbar), wide ? findsNothing : findsOneWidget);
    for (final (door, label) in [
      ('Heading', 'Heading 1'),
      ('List', 'Bullets'),
      ('Style', 'Strike'),
      ('Insert', 'Tag'),
    ]) {
      await t.tap(_button(door));
      await t.pump();
      await t.pump(const Duration(milliseconds: 110));
      await shot(t, 'toolbar-${door.toLowerCase()}-halfway');
      await _settle(t);
      expect(_button(label), findsWidgets);
      await shot(t, 'toolbar-${door.toLowerCase()}');
      if (wide) {
        await t.tapAt(t.getCenter(find.byType(NoteEditor)) + const Offset(0, 100)); // closes the menu
        await _settle(t);
        expect(_button(label), findsNothing);
      } else if (door == 'Insert') {
        await _press(t, 'Callout');
        expect(_button('Callout: Note'), findsOneWidget);
        await shot(t, 'toolbar-callout');
        await _press(t, 'Back');
        await _press(t, 'Back'); // the keyboard back
      } else {
        await _press(t, 'Back');
      }
    }
    expect(_button('Style'), findsOneWidget);
  });
}
