// The themes (internal 1244), here in Settings › Appearance: every theme a card in one list; a
// link pasted into Import is fetched, shown and added (its font downloaded into the vault's
// `.noteduo/fonts/`), a file chosen, a theme renamed, exported, deleted; the look on screen
// saved as one. Mock files and a fake network; a phone's Settings.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/theme_adder.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:theme_files/theme_files.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../shell/support.dart';
import 'themes_support.dart';

const _solarized = '''
{
  "format": "noteduo-theme",
  "light": { "background": "#FDF6E3", "foreground": "#073642", "primary": "#268BD2" },
  "dark": { "background": "#002B36", "foreground": "#EEE8D5", "primary": "#268BD2" }
}
''';

/// Opens Import, pastes [text] there and waits for it to be read.
Future<void> _import(WidgetTester tester, String text) async {
  if (key('theme-add-text').evaluate().isEmpty) await tapKey(tester, 'theme-add');
  await typeIn(tester, 'theme-add-text', text);
  await tester.pump(ThemeAdder.pause);
  await tester.pumpAndSettle();
}

/// The page's cards, as they stand.
List<String> _ids(WidgetTester tester) => [
  for (final card in tester.widgetList<ThemeCard>(find.byType(ThemeCard, skipOffstage: false))) card.id,
];

void main() {
  testWidgets('a link: fetched, shown, added and used; its font kept in the vault', (tester) async {
    final web = FakeWeb();
    await openThemes(tester, web: web);
    await _import(tester, oceanLink);
    expect(web.asked.first, Uri.parse(oceanLink));
    expect(
      find.descendant(of: find.byType(ThemeAdder), matching: find.byType(ThemeSketch)),
      findsNWidgets(2),
      reason: 'by day and by night',
    );
    expect(find.descendant(of: key('theme-add-name'), matching: find.text('Ocean')), findsOneWidget);
    expect(find.textContaining('Architects Daughter'), findsOneWidget, reason: 'the font it brings');

    await tapKey(tester, 'theme-add-use');
    expect(find.byType(ThemeAdder), findsNothing, reason: 'back on the page, in the new look');
    expect((await keptThemes(tester)).keys, ['ocean']);
    expect((await keptLook(tester))!['theme'], 'vault:ocean');
    expect(await sessionOf(tester).vault.metadataFiles('fonts'), ['Architects Daughter-400.ttf']);
    final theme = FTheme.of(themesPage(tester));
    expect(theme.colors.background, const Color(0xFFF0F8FF));
    expect(theme.typography.body.md.fontFamily, 'Architects Daughter');
    expect(key('theme-in-use-vault:ocean'), findsOneWidget);
    expect(find.text('Added “Ocean” to this vault.'), findsOneWidget);
    await closeThemes(tester);
  });

  testWidgets('a theme the vault has already is used, not added again', (tester) async {
    await openThemes(tester, web: FakeWeb());
    await _import(tester, oceanLink);
    await tapKey(tester, 'theme-add-save');
    await tester.pump(const Duration(seconds: 6));
    expect((await keptLook(tester))?['theme'], isNull, reason: 'only kept');
    await _import(tester, ocean);
    await tapKey(tester, 'theme-add-use');
    expect((await keptThemes(tester)).keys, ['ocean']);
    expect((await keptLook(tester))!['theme'], 'vault:ocean');
    expect(find.text('“Ocean” is in this vault already.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await _import(tester, ocean.replaceFirst('"radius":0.8', '"radius":0.8,"border":2'));
    await tapKey(tester, 'theme-add-save');
    expect((await keptThemes(tester)).length, 2, reason: 'another border is another theme');
    await closeThemes(tester);
  });

  testWidgets('what isn’t a theme, or can’t be fetched, says why; nothing is added', (tester) async {
    await openThemes(tester, web: FakeWeb());
    await _import(tester, 'not a theme');
    expect(key('theme-add-error'), findsOneWidget);
    expect(key('theme-add-use'), findsNothing);
    await _import(tester, 'https://example.com/theme.json');
    expect(find.text('Not found.'), findsOneWidget);
    expect(await sessionOf(tester).vault.readMetadata('themes'), isNull);
    await closeThemes(tester);
  });

  testWidgets('a file chosen is read at once; Add keeps it without using it', (tester) async {
    final files = FakeThemeFiles((
      name: 'Paper.theme.json',
      text: themeFileText(builtinTheme('manuscript')!.doc),
    ));
    await openThemes(tester, files: files);
    await tapKey(tester, 'theme-add');
    await tapKey(tester, 'theme-add-file');
    expect(find.descendant(of: key('theme-add-name'), matching: find.text('Manuscript')), findsOneWidget);
    await tapKey(tester, 'theme-add-save');
    expect((await keptThemes(tester)).keys, ['manuscript']);
    expect(await keptLook(tester), isNull, reason: 'still the default');
    expect(key('theme-card-vault:manuscript'), findsOneWidget);
    await closeThemes(tester);
  });

  testWidgets('one list: the app’s own, then the vault’s by name; picking one moves none', (tester) async {
    await openThemes(tester);
    final themes = ProviderScope.containerOf(themesPage(tester)).read(vaultThemesProvider.notifier);
    for (final name in ['Zebra', 'apple']) {
      await themes.add(ThemeDoc(name: name, light: const {'primary': 0xFF336699}));
    }
    await tester.pumpAndSettle();
    final cards = _ids(tester);
    expect(cards, [
      'default',
      for (final b in builtinThemes.skip(1)) 'builtin:${b.id}',
      'vault:apple',
      'vault:zebra',
    ]);
    await tapKey(tester, 'theme-card-vault:zebra');
    expect(key('theme-in-use-vault:zebra'), findsOneWidget);
    expect(_ids(tester), cards);
    await closeThemes(tester);
  });

  testWidgets('a vault theme renamed, exported, deleted; a built-in one only exported', (tester) async {
    final files = FakeThemeFiles();
    await openThemes(tester, files: files);
    await _import(tester, _solarized);
    await typeIn(tester, 'theme-add-name', 'Solarized');
    await tapKey(tester, 'theme-add-use');
    const id = 'vault:solarized';

    await themeMenuOf(tester, id);
    await tapKey(tester, 'theme-rename-$id');
    await typeIn(tester, 'name-field', 'Sun');
    await tapKey(tester, 'name-done');
    expect(((await keptThemes(tester))['solarized']! as Map)['name'], 'Sun');
    expect((await keptLook(tester))!['theme'], id, reason: 'its id stays');

    await themeMenuOf(tester, id);
    await tapKey(tester, 'theme-export-$id');
    expect([for (final (name, _) in files.saved) name], ['Sun.theme.json']);
    expect(readThemeFile(files.saved.first.$2).light['background'], 0xFFFDF6E3);

    await themeMenuOf(tester, id);
    await tapKey(tester, 'theme-delete-$id');
    await tapKey(tester, 'theme-delete-cancel');
    expect((await keptThemes(tester)).keys, ['solarized'], reason: 'asked first');
    await themeMenuOf(tester, id);
    await tapKey(tester, 'theme-delete-$id');
    await tapKey(tester, 'theme-delete-confirm');
    expect(await keptThemes(tester), isEmpty);
    expect((await keptLook(tester))!['theme'], isNull, reason: 'back to the default');

    await themeMenuOf(tester, 'builtin:cyberpunk');
    expect(key('theme-export-builtin:cyberpunk'), findsOneWidget);
    expect(key('theme-delete-builtin:cyberpunk'), findsNothing);
    expect(key('theme-rename-builtin:cyberpunk'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await closeThemes(tester);
  });

  testWidgets('Duplicate keeps the look on screen, changes and all, as a theme of the vault’s and uses it', (
    tester,
  ) async {
    await openThemes(tester);
    ProviderScope.containerOf(themesPage(tester)) // the user's corners
        .read(appearanceProvider.notifier)
        .change((o) => o.copyWith(custom: const ThemeDoc(radius: 0)));
    await tapKey(tester, 'theme-more');
    await tapKey(tester, 'theme-duplicate-default');
    final look = (await keptLook(tester))!;
    expect((look['theme'], look['custom']), ('vault:duo-copy', null), reason: 'held by the theme now');
    expect(((await keptThemes(tester))['duo-copy']! as Map)['radius'], 0);
    expect(key('theme-in-use-vault:duo-copy'), findsOneWidget);
    await tapKey(tester, 'theme-card-default');
    expect((await keptLook(tester))!['custom'], {'radius': 0.0}, reason: 'its changes stay with it');
    await closeThemes(tester);
  });

  testWidgets('the one in use exported from ⋯', (tester) async {
    final files = FakeThemeFiles();
    await openThemes(tester, files: files);
    await tapKey(tester, 'theme-card-builtin:cyberpunk');
    await tapKey(tester, 'theme-more');
    await tapKey(tester, 'theme-export-builtin:cyberpunk');
    expect([for (final (name, _) in files.saved) name], ['Cyberpunk.theme.json']);
    await closeThemes(tester);
  });

  testWidgets('colors a theme brings that can’t be read are moved, and it says how many', (tester) async {
    await openThemes(tester);
    await _import(
      tester,
      '{"light": {"background": "#FFFFFF", "foreground": "#CCCCCC", "primary": "#336699"}}',
    );
    expect(key('theme-add-mended'), findsOneWidget);
    await closeThemes(tester);
  });

  testWidgets('a read-only folder: its themes can be used and exported, none added', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Alpha', path: '/Alpha');
    await openThemes(tester, store: MemoryVaultRegistryStore(const VaultList([picked], 'a')));
    expect(key('theme-add'), findsNothing);
    expect(find.textContaining('Read-only'), findsOneWidget);
    await tapKey(tester, 'theme-more');
    expect(key('theme-export-default'), findsOneWidget);
    expect(key('theme-duplicate-default'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-card-builtin:cyberpunk');
    expect(key('theme-in-use-builtin:cyberpunk'), findsOneWidget);
    await closeThemes(tester);
  });

  for (final (name, size) in [('a phone', const Size(393, 852)), ('a window', const Size(1180, 820))]) {
    testWidgets('$name: every way in can be reached and hit', (tester) async {
      await openThemes(tester, size: size);
      await tapKey(tester, 'theme-add');
      for (final id in ['theme-add-text', 'theme-add-paste', 'theme-add-file']) {
        expectOnScreen(tester, key(id), reason: id);
        expectHittable(tester, key(id));
      }
      await closeThemes(tester);
    });
  }
}
