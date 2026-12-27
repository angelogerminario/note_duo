// Settings: the open vault and what it holds, its folders (saved in its .noteduo, never in a
// read-only one), the appearance (a device preference), About; opened from the sidebar's foot,
// ⌘, and the palette. A phone's list here; the wide layout in settings_layout_test. Mock files
// in memory.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/caret_speed.dart';
import 'package:note_duo/editor/editor_scope.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

const _notes = {'Ideas.md': '# Ideas', 'Projects/Plan.md': '# Plan', 'Projects/chart.png': 'png'};

const _picked = VaultRecord(
  id: 'a',
  kind: VaultKind.folder,
  name: 'Alpha',
  folderName: 'Alpha',
  bookmark: 'bm',
);

Finder _key(String key) => find.byKey(Key(key));

/// Scrolls Settings until [key] shows, then taps it.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('⌘, and the sidebar open Settings: the vault, its contents, the app, About', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen());
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    expect(_key('settings-root'), findsOneWidget);
    expect(find.descendant(of: _key('settings-vault'), matching: find.text('Alpha')), findsOneWidget);
    expect(find.textContaining('2 notes · 1 file'), findsOneWidget);
    for (final later in ['Vault', 'Sync', 'Encryption', 'Editor']) {
      expect(find.text(later), findsOneWidget);
    }
    expect(find.text('Development build'), findsOneWidget);
    expect(find.text('Obsidian Markdown'), findsOneWidget);
    await _tap(tester, 'settings-back');
    expect(_key('settings-screen'), findsNothing);

    // Settings is a row of Notes' sidebar (internal 1015), a phone Home's gear (internal
    // 1184).
    await _tap(tester, 'open-settings');
    expect(_key('settings-root'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(_key('settings-screen'), findsNothing, reason: 'Escape closes it');
    await closeApp(tester);
  });

  testWidgets('the palette has Settings…', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen());
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    await tester.enterText(find.byType(EditableText).last, 'settings');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('command:app.settings')));
    await tester.pumpAndSettle();
    expect(_key('settings-root'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the page width and the toolbar are kept as device preferences and change an open note', (
    tester,
  ) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(_notes),
      alphaOpen(),
      preferences: preferences,
      size: const Size(1600, 1000),
    );
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    final page = tester.widget<NoteEditor>(find.byType(NoteEditor).first);
    expect(page.pageWidth, 700, reason: 'Small by default');
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await tester.tap(settingsNav('editor'));
    await tester.pumpAndSettle();
    await _tap(tester, 'editor-toolbar');
    await _tap(tester, 'editor-toolbar-${ToolbarShown.never.index}');
    expect(find.descendant(of: _key('editor-toolbar'), matching: find.text('Never')), findsOneWidget);
    await _tap(tester, 'caret-speed');
    await _tap(tester, 'caret-speed-${CaretSpeed.fast.index}');
    expect(find.descendant(of: _key('caret-speed'), matching: find.text('Fast')), findsOneWidget);
    expect(preferences.saved?['editor.caretSpeed'], 'fast');
    await _tap(tester, 'page-width');
    await _tap(tester, 'page-width-${PageWidth.large.index}');
    expect(find.descendant(of: _key('page-width'), matching: find.text('Large')), findsOneWidget);
    expect(preferences.saved?['note.pageWidth'], 'large');
    expect(find.descendant(of: _key('web-content'), matching: find.text('Always')), findsOneWidget);
    await _tap(tester, 'web-content');
    await _tap(tester, 'web-content-${WebContent.never.index}');
    expect(preferences.saved?['web.content'], 'never');
    expect(preferences.saved?['editor.toolbar'], 'never');
    expect(find.byType(NoteStrip, skipOffstage: false), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    expect(tester.widget<NoteEditor>(find.byType(NoteEditor).first).pageWidth, 1200);
    await closeApp(tester);
  });

  testWidgets('the appearance changes the app; its theme is kept in the vault, the whole on the device', (
    tester,
  ) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), preferences: preferences);
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, 'settings-appearance');
    expect(find.text('Appearance'), findsOneWidget, reason: 'the page’s title in the app bar');
    await _tap(tester, 'theme-mode-2'); // Dark
    expect(FTheme.of(tester.element(_key('settings-appearance-page'))).colors.brightness, Brightness.dark);
    await _tap(tester, 'theme-card-builtin:plum');
    expect(
      preferences.saved?['appearance.theme'],
      const ThemeOptions(mode: AppearanceMode.dark, theme: 'builtin:plum').toJson(),
    );
    expect(await sessionOf(tester).vault.readMetadata('appearance'), {
      'accent': 'base',
      'mode': 'dark',
      'theme': 'builtin:plum',
      'version': 2,
    }, reason: 'for every device that opens the vault (FILE_FORMATS.md "Appearance")');

    await tester.pump(Notices.undoFor); // the notice over the page goes
    await tester.pumpAndSettle();
    // Reset to Defaults: every option back at once, kept too, and it is off.
    await _tap(tester, 'theme-reset');
    expect(preferences.saved?['appearance.theme'], const ThemeOptions().toJson());
    expect(
      FTheme.of(tester.element(_key('settings-appearance-page'))).colors.brightness,
      Brightness.light,
      reason: 'the test device is light',
    );
    expect(tester.widget<FTile>(_key('theme-reset')).onPress, isNull);
    await tester.pump(const Duration(seconds: 7)); // the notices go
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets('Folders: where new things go, in words; a choice in the menu, a folder picked, a path '
      'typed are kept in the vault as Obsidian-style paths', (tester) async {
    final host = await hostWith(_notes);
    await pumpNoteDuo(tester, host, alphaOpen());
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, 'settings-folders');
    expect(_key('settings-vault-page'), findsOneWidget);
    expect(find.text('Vault'), findsOneWidget, reason: 'the page’s title on a phone');
    void says(String row, String place) => expect(
      find.descendant(of: _key(row), matching: find.text(place)),
      findsOneWidget,
      reason: row,
    );
    Future<Map<Object?, Object?>> saved() async =>
        jsonDecode(utf8.decode(await host.files['a']!.read('.noteduo/vault.json'))) as Map;
    says('folder-notes', 'Vault root');
    says('folder-attachments', 'Next to each note');
    says('folder-drawings', 'attachments/drawings');

    // A folder of the vault, picked from its tree.
    await _tap(tester, 'folder-notes');
    expect(_key('folder-notes-beside'), findsNothing, reason: 'attachments only');
    await _tap(tester, 'folder-notes-pick');
    await tester.tap(find.byKey(const ValueKey('move-to-Projects')));
    await tester.pumpAndSettle();
    says('folder-notes', 'Projects');
    expect((await saved())['newNoteFolder'], 'Projects');

    // Any path typed, cleaned up; one starting with ./ is next to each note.
    await _tap(tester, 'folder-attachments');
    await _tap(tester, 'folder-attachments-type');
    await tester.enterText(find.byType(EditableText).last, ' ./Files/ ');
    await _tap(tester, 'folder-path-done');
    says('folder-attachments', 'Next to each note, in Files');
    expect((await saved())['attachmentFolder'], './Files');

    // Back to next to each note, and drawings at the root.
    await _tap(tester, 'folder-attachments');
    await _tap(tester, 'folder-attachments-beside');
    says('folder-attachments', 'Next to each note');
    expect((await saved())['attachmentFolder'], './attachments');
    await _tap(tester, 'folder-drawings');
    await _tap(tester, 'folder-drawings-root');
    says('folder-drawings', 'Vault root');
    expect((await saved())['drawingFolder'], '');
    await closeApp(tester);
  });

  testWidgets('the writing guide is turned off and on again', (tester) async {
    final host = await hostWith(_notes);
    await pumpNoteDuo(tester, host, alphaOpen());
    final files = host.files['a']!;
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, 'settings-folders');
    Future<bool> off() async =>
        (jsonDecode(utf8.decode(await files.read('.noteduo/vault.json'))) as Map)['writingGuide'] == false;
    await _tap(tester, 'writing-guide');
    expect(await off(), isTrue);
    await _tap(tester, 'writing-guide');
    expect(await off(), isFalse);
    expect(await files.read(WritingGuide.path.value), WritingGuide.bytes);
    await _tap(tester, 'writing-guide');
    expect(await files.stat(WritingGuide.path.value), isNull);
    await closeApp(tester);
  });

  testWidgets('a read-only vault shows its folders and writes nothing', (tester) async {
    final host = await hostWith(_notes);
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([_picked], 'a')));
    final before = await host.files['a']!.read('.noteduo/vault.json');
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    expect(find.descendant(of: _key('settings-vault'), matching: find.text('Read-only')), findsOneWidget);
    await _tap(tester, 'settings-folders');
    expect(_key('folders-read-only'), findsOneWidget);
    await _tap(tester, 'folder-notes');
    expect(_key('folder-notes-menu'), findsNothing, reason: 'its row does nothing');
    await _tap(tester, 'writing-guide');
    expect(await host.files['a']!.read('.noteduo/vault.json'), before);
    await closeApp(tester);
  });

  testWidgets('About › Error Log: none, then the errors with Copy and Clear', (tester) async {
    final errors = ErrorLog.memory(build: () => '1.0 (1)', clock: () => DateTime.utc(2026, 11, 24));
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), errorLog: errors);
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await tester.ensureVisible(_key('settings-error-log'));
    expect(find.descendant(of: _key('settings-error-log'), matching: find.text('None')), findsOneWidget);
    await _tap(tester, 'settings-error-log');
    expect(_key('error-log-empty'), findsOneWidget);

    // In the test's zone: a memory log needs no real time.
    unawaited(errors.record(StateError('bad'), null, context: 'while saving'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 error'), findsOneWidget);
    expect(find.textContaining('while saving: Bad state: bad'), findsOneWidget);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _tap(tester, 'error-log-copy');
    expect(copied, errors.text.value);
    expect(find.text('Copied'), findsOneWidget);
    await _tap(tester, 'error-log-clear');
    expect(errors.text.value, isEmpty);
    expect(_key('error-log-empty'), findsOneWidget);
    await closeApp(tester);
  });
}
