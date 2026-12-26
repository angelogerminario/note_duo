// A note's mode (internal PARITY M20): the header's menu switches the note between live preview,
// source (every block as written) and reading (not editable); the default comes from Settings ›
// App › Editor, a choice in the menu holds for that note.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/note_mode.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

void main() {
  const text = '# Title\n\nSome **bold** text\n\nEnd\n';
  final notes = {'Modes.md': text, 'Other.md': 'Other *note*\n'};
  NoteEditor editor(WidgetTester t) => t.widget<NoteEditor>(find.byType(NoteEditor));
  NoteEditorState state(WidgetTester t) => t.state<NoteEditorState>(find.byType(NoteEditor));
  final bold = find.textContaining('**bold**', findRichText: true);

  Future<void> choose(WidgetTester t, NoteMode mode) async {
    // The header's menu, or on a phone ⋯'s (internal 1083).
    final header = find.byKey(const Key('note-mode'));
    await t.tap(header.evaluate().isNotEmpty ? header : find.byKey(const Key('phone-more')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400)); // a popover in a regular window never settles
    await t.tap(find.byKey(ValueKey('note-mode-${mode.name}')));
    await t.pumpAndSettle();
  }

  testWidgets('source shows every marker; reading takes no caret; back to live preview', (t) async {
    await pumpNoteDuo(t, await hostWith(notes), alphaOpen(), size: const Size(400, 800));
    tabsOf(t).open(note('Modes.md'));
    await t.pumpAndSettle();
    expect(editor(t).mode, NoteMode.livePreview);
    expect(bold, findsNothing, reason: 'markers hidden away from the caret');

    await choose(t, NoteMode.source);
    expect(editor(t).mode, NoteMode.source);
    expect(bold, findsOneWidget);
    expect(find.textContaining('# Title', findRichText: true), findsOneWidget);

    await choose(t, NoteMode.reading);
    expect(bold, findsNothing);
    await t.tap(find.textContaining('End', findRichText: true));
    await t.pumpAndSettle();
    expect(state(t).canEdit, isFalse);
    expect(state(t).ime.attached, isFalse, reason: 'no keyboard');

    await choose(t, NoteMode.livePreview);
    expect(state(t).canEdit, isTrue);
    await closeApp(t);
  });

  testWidgets('the default is a device preference; a note\'s own choice holds over it', (t) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      t,
      await hostWith(notes),
      alphaOpen(),
      preferences: preferences,
      size: const Size(1200, 800),
    );
    tabsOf(t).open(note('Modes.md'));
    await t.pumpAndSettle();
    await choose(t, NoteMode.source);
    await press(t, LogicalKeyboardKey.comma, meta: true);
    await t.tap(settingsNav('editor'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('default-note-mode')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('default-note-mode')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key('default-note-mode-${NoteMode.reading.index}')));
    await t.pumpAndSettle();
    expect(preferences.saved?['note.mode'], 'reading');
    await press(t, LogicalKeyboardKey.escape);
    tabsOf(t).open(note('Other.md'));
    await t.pumpAndSettle();
    expect(editor(t).mode, NoteMode.reading);
    tabsOf(t).open(note('Modes.md'));
    await t.pumpAndSettle();
    expect(editor(t).mode, NoteMode.source);
    await closeApp(t);
  });
}
