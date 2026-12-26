// The quick list of themes: the arrows try one on the whole app, Enter keeps it, Escape goes back,
// the right arrow goes on to Settings › Appearance; on a phone a tap tries and Keep keeps. Mock files
// in memory.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/theme_list.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/settings/settings.dart' show SettingsPage;
import 'package:note_duo/shell/app_menus.dart' show openAppSettings;
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:theme_files/theme_files.dart';

import '../layout_rules.dart';
import '../shell/support.dart';
import 'themes_support.dart';

/// Opens the list as its command does.
Future<void> openThemeList(WidgetTester tester) async {
  final page = tester.element(find.byType(WorkspaceScreen));
  unawaited(
    showThemeList(page, page as WidgetRef, onAdjust: () => openAppSettings(page, SettingsPage.appearance)),
  );
  await tester.pumpAndSettle();
  expect(key('theme-list'), findsOneWidget);
}

Future<void> _open(WidgetTester tester, {Size size = const Size(1200, 860)}) async {
  await pumpNoteDuo(tester, await hostWith(const {'Ideas.md': '# Ideas'}), alphaOpen(), size: size);
  containerOf(tester).read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.red));
  await tester.pumpAndSettle();
  await openThemeList(tester);
}

ThemeOptions _options(WidgetTester tester) => containerOf(tester).read(appearanceProvider);

Future<void> _keys(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await press(tester, key);
  }
}

void main() {
  final second = 'builtin:${builtinThemes[1].id}', third = 'builtin:${builtinThemes[2].id}';

  testWidgets('arrows try a theme on the app without keeping it; Escape goes back', (tester) async {
    await _open(tester);
    await _keys(tester, LogicalKeyboardKey.arrowDown, 2);
    expect(_options(tester).theme, third);
    final kept = await keptLook(tester);
    expect((kept!['theme'], kept['accent']), (null, 'red'), reason: 'only shown');
    await _keys(tester, LogicalKeyboardKey.escape);
    expect(key('theme-list'), findsNothing);
    expect((_options(tester).theme, _options(tester).accent), (defaultThemeId, AccentColor.red));
    await closeApp(tester);
  });

  testWidgets('Enter keeps it, with Undo; the changes on the one before stay with it', (tester) async {
    await _open(tester);
    await _keys(tester, LogicalKeyboardKey.arrowDown);
    await _keys(tester, LogicalKeyboardKey.enter);
    expect((await keptLook(tester))!['theme'], second);
    await tapKey(tester, 'notice-undo');
    expect((_options(tester).theme, _options(tester).accent), (defaultThemeId, AccentColor.red));
    await closeThemes(tester);
  });

  testWidgets('a name typed finds it and tries it; → goes on in Settings', (tester) async {
    await _open(tester);
    await typeIn(tester, 'theme-list-field', 'dus');
    expect(_options(tester).theme, 'builtin:dusk');
    expect(key('theme-row-builtin:plum'), findsNothing);
    await _keys(tester, LogicalKeyboardKey.arrowRight);
    expect(key('settings-appearance-page'), findsOneWidget);
    expect((await keptLook(tester))!['theme'], 'builtin:dusk');
    await closeThemes(tester);
  });

  testWidgets('a click keeps one', (tester) async {
    await _open(tester);
    await tapKey(tester, 'theme-row-$third');
    expect(key('theme-list'), findsNothing);
    expect((await keptLook(tester))!['theme'], third);
    await closeThemes(tester);
  });

  testWidgets('a phone: a tap tries, Keep keeps, a tap outside goes back', (tester) async {
    await _open(tester, size: const Size(393, 852));
    expectOnScreen(tester, key('theme-list-keep'));
    expect(tester.getTopLeft(key('theme-list')).dy, greaterThan(852 * 0.35), reason: 'the app in view');
    await tapKey(tester, 'theme-row-$second');
    expect(key('theme-list'), findsOneWidget);
    expect(_options(tester).theme, second);
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    expect(_options(tester).theme, defaultThemeId);

    await openThemeList(tester);
    for (final b in builtinThemes.skip(1)) {
      final row = key('theme-row-builtin:${b.id}');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expectHittable(tester, row);
    }
    await tapKey(tester, 'theme-row-$third');
    await tapKey(tester, 'theme-list-keep');
    expect((await keptLook(tester))!['theme'], third);
    await closeThemes(tester);
  });
}
