// Hiding the editing toolbar (Settings › Editor, View › Toggle Toolbar and its key, a right click on it)
// and the menu bar's Format, which acts on the note typed in last. Mock notes only.
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';
import 'package:note_duo/services/device_preferences.dart';
import 'package:note_duo/shell/format_menu.dart';

import 'support.dart';

final strip = find.byType(NoteStrip);

ToolbarShown chosen(WidgetTester t) => containerOf(t).read(ToolbarShown.preference.provider);

Future<void> openA(WidgetTester t, Size size) async {
  await pumpNoteDuo(t, await hostWith({'A.md': 'one two\n'}), alphaOpen(), size: size);
  tabsOf(t).open(note('A.md'));
  await t.pumpAndSettle();
}

Future<void> toggleKey(WidgetTester t) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await t.sendKeyEvent(LogicalKeyboardKey.keyT);
  await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a right click on it hides it, the text with the room; its key brings it back', (t) async {
    await openA(t, const Size(1100, 800));
    final editor = t.state(find.byType(NoteEditor));
    final page = find.byType(NoteEditor);
    expect(strip, findsOneWidget);
    await t.tapAt(t.getCenter(strip), buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await t.tap(find.text('Hide Toolbar'));
    await t.pumpAndSettle();
    expect(strip, findsNothing);
    expect(chosen(t), ToolbarShown.never);
    expect(t.state(page), editor);
    await toggleKey(t);
    expect(strip, findsOneWidget);
    expect(chosen(t), ToolbarShown.always);
    await closeApp(t);
  });

  testWidgets('a phone’s stays: there it is the only way', (t) async {
    await openA(t, const Size(393, 852));
    await containerOf(
      t,
    ).read(devicePreferencesProvider.notifier).set(ToolbarShown.preference, ToolbarShown.never);
    await t.tap(find.byType(NoteEditor));
    await t.pumpAndSettle();
    expect(find.byType(PhoneToolbar), findsOneWidget);
    await closeApp(t);
  });

  testWidgets('Format acts on the note typed in, grey when none is', (t) async {
    await openA(t, const Size(1100, 800));
    EditorBar? bar;
    int now() => formatsNow(bar);
    final context = t.element(find.byType(NoteEditor));
    final last = EditorScope.lastOf(context)!;
    expect(last.value, isNull);
    expect(formatMenu(bar, now()).expand(_flat).where((i) => i.onSelected != null), isEmpty);
    final editor = t.state<NoteEditorState>(find.byType(NoteEditor));
    await t.tap(find.byType(NoteEditor));
    await t.pumpAndSettle();
    bar = last.value;
    expect(bar, editor.bar);
    editor.select(const TextSel(0, 3));
    await t.pump();
    final items = formatMenu(bar, now()).expand(_flat).toList();
    PlatformMenuItem item(String label) => items.firstWhere((i) => i.label == label);
    item('Bold').onSelected!();
    await t.pump();
    expect(editor.doc.text, '**one** two\n');
    item('Heading 2').onSelected!();
    await t.pump();
    expect(editor.doc.text, '## **one** two\n');
    expect(
      [
        for (final name in EditorName.values)
          if (!items.any((i) => i.label == name.label)) name.label,
      ],
      ['Date', 'Callout', 'Undo', 'Redo'],
      reason: 'two are menus of their kinds, two are in Edit',
    );
    expect(items.where((i) => i.shortcut?.triggers?.contains(LogicalKeyboardKey.tab) ?? false), isEmpty);
    // The note closed: nothing is held on to.
    tabsOf(t).goHome();
    await t.pumpAndSettle();
    bar = last.value;
    expect(now(), 0);
    await closeApp(t);
  });
}

/// The items one can press, out of their groups and submenus.
Iterable<PlatformMenuItem> _flat(PlatformMenuItem item) => switch (item) {
  PlatformMenuItemGroup(:final members) => members.expand(_flat),
  PlatformMenu(:final menus) => menus.expand(_flat),
  _ => [item],
};
