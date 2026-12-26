// The slash menu (internal PARITY B1): `/` offers the templates at the caret, the query filters them,
// Return or a tap inserts the chosen one in place of `/query`, ↑↓ choose, Escape closes it until the
// next `/`.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/suggestion_menu.dart';

import 'support.dart';

const note = 'Intro\n\n';

Finder get menu => find.byType(SuggestionMenu);

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
}

void main() {
  editorTest('/ opens the menu; the query filters it; Return inserts', note, (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, '/');
    await settle(t);
    expect(menu, findsOneWidget);
    expect(find.text('Heading 1'), findsOneWidget);
    await typeKeys(t, h.editor, 'tab');
    await settle(t);
    expect(find.text('Table'), findsOneWidget);
    expect(find.text('Heading 1'), findsNothing);
    await send(t, h.editor, insert(h.editor, '\n')); // the on-screen keyboard's Return
    await settle(t);
    expect(h.editor.doc.text, startsWith('Intro\n\n| Column 1 | Column 2 |\n| --- | --- |\n'));
    expect(menu, findsNothing);
  });

  editorTest('a tap on a row inserts it', note, (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, '/quo');
    await settle(t);
    await t.tap(find.text('Quote').first);
    await settle(t);
    expect(h.editor.doc.text, 'Intro\n\n> ');
    expect(h.editor.doc.selection.head, h.editor.doc.text.length);
  });

  editorTest('arrows choose, Escape closes until the next /', note, (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, '/h');
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    expect(h.editor.doc.text, 'Intro\n\n## ');

    await typeKeys(t, h.editor, 'A /');
    await settle(t);
    expect(menu, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(menu, findsNothing);
    await typeKeys(t, h.editor, 'x');
    await settle(t);
    expect(menu, findsNothing, reason: 'closed for this /');
    await typeKeys(t, h.editor, ' /');
    await settle(t);
    expect(menu, findsOneWidget, reason: 'a new / opens it again');
  }, platform: TargetPlatform.macOS);

  editorTest('no menu mid-word or with nothing matching', note, (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, 'and/or');
    await settle(t);
    expect(menu, findsNothing);
    await typeKeys(t, h.editor, ' /zzzz');
    await settle(t);
    expect(menu, findsNothing);
  });
}
