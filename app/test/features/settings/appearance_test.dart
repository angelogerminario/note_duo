// Settings › Appearance: the themes, the mode, this device's sizes, Reset (what is
// changed on a theme: theme_pages_test.dart). Mock files in memory; a phone's
// Settings where not said.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';

const _notes = {'Ideas.md': '# Ideas'};

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _openAppearance(WidgetTester tester, {Size size = const Size(590, 1200)}) async {
  await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: size);
  await press(tester, LogicalKeyboardKey.comma, meta: true);
  if (_key('settings-appearance').evaluate().isNotEmpty) return _tap(tester, 'settings-appearance');
  await tester.tap(settingsNav('appearance'));
  await tester.pumpAndSettle();
}

BuildContext _page(WidgetTester tester) => tester.element(_key('settings-appearance-page'));

Future<Map<String, Object?>> _look(WidgetTester tester) async =>
    (await sessionOf(tester).vault.readMetadata('appearance'))! as Map<String, Object?>;

/// Waits a notice out, then closes the app.
Future<void> _close(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 7));
  await tester.pumpAndSettle();
  await closeApp(tester);
}

void main() {
  testWidgets('a theme’s card, tapped, makes it the vault’s and colours the app; Undo goes back, and the '
      'changes with it', (tester) async {
    await _openAppearance(tester);
    expect(_key('theme-in-use-default'), findsOneWidget);
    containerOf(tester).read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.red));
    await tester.pumpAndSettle();
    await _tap(tester, 'theme-card-builtin:cyberpunk');
    expect(((await _look(tester))['theme'], (await _look(tester))['accent']), ('builtin:cyberpunk', 'base'));
    final cyberpunk = builtinTheme('cyberpunk')!.doc;
    expect(FTheme.of(_page(tester)).colors.primary, Color(cyberpunk.light['primary']!));
    expect(_key('theme-in-use-builtin:cyberpunk'), findsOneWidget);
    await _tap(tester, 'notice-undo');
    expect(((await _look(tester))['theme'], (await _look(tester))['accent']), (null, 'red'));
    await _close(tester);
  });

  testWidgets('a theme picked keeps every card in its place', (tester) async {
    await _openAppearance(tester);
    final card = _key('theme-card-builtin:${builtinThemes[1].id}');
    final at = tester.getRect(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.getRect(card), at);
    await _close(tester);
  });

  testWidgets('Reset takes everything back at once; Undo brings it back', (tester) async {
    await _openAppearance(tester);
    containerOf(tester)
        .read(appearanceProvider.notifier)
        .change((o) => o.themed('builtin:dusk').copyWith(custom: const ThemeDoc(radius: 0)));
    await tester.pumpAndSettle();
    await _tap(tester, 'theme-reset');
    expect(containerOf(tester).read(appearanceProvider), const ThemeOptions());
    await _tap(tester, 'notice-undo');
    expect((await _look(tester))['theme'], 'builtin:dusk');
    expect((await _look(tester))['custom'], {'radius': 0.0});
    await _close(tester);
  });

  testWidgets('every Appearance control can be reached and hit', (tester) async {
    await _openAppearance(tester);
    // The modes are a bar's tabs, side by side: each as tall as the bar.
    final modes = find.ancestor(of: _key('theme-mode-0'), matching: find.byType(FTabs));
    expectOnScreen(tester, modes);
    expect(tester.getSize(modes).height, greaterThanOrEqualTo(44));
    containerOf(tester).read(appearanceProvider.notifier).change((o) => o.copyWith(accent: AccentColor.red));
    for (final key in [
      'theme-more',
      'theme-card-default',
      for (final b in builtinThemes.skip(1)) 'theme-card-builtin:${b.id}',
      'theme-add',
      'theme-device',
      'theme-reset',
    ]) {
      await tester.ensureVisible(_key(key));
      await tester.pumpAndSettle();
      expectOnScreen(tester, _key(key), reason: key);
      expectHittable(tester, _key(key));
    }
    await closeApp(tester);
  });

  testWidgets('Scale: 90% makes forui’s text, buttons and the app’s spacing smaller, on this device only', (
    tester,
  ) async {
    await _openAppearance(tester);
    await _tap(tester, 'theme-device');
    BuildContext page() => tester.element(_key('settings-device-page'));
    FThemeData forui() => FTheme.of(page());
    final (text, button, gap) = (
      forui().typography.body.md.fontSize!,
      forui().buttonStyles.primary.md.contentStyle.constraints.minHeight,
      page().tokens.gap,
    );
    await _tap(tester, 'theme-scale');
    await _tap(tester, 'theme-scale-${ScaleChoice.x90.index}');
    expect(forui().typography.body.md.fontSize, closeTo(text * 0.9, 0.01));
    expect(forui().buttonStyles.primary.md.contentStyle.constraints.minHeight, closeTo(button * 0.9, 0.01));
    expect(page().tokens.gap, lessThan(gap));
    expect((await _look(tester)).containsKey('scale'), isFalse, reason: 'the device’s, not the vault’s');
    await _tap(tester, 'theme-scale');
    await _tap(tester, 'theme-scale-${ScaleChoice.x100.index}');
    expect(forui().typography.body.md.fontSize, text);
    await closeApp(tester);
  });

  testWidgets('a switch’s row is no taller than a choice’s row beside it; a tap on it flips it', (
    tester,
  ) async {
    await _openAppearance(tester);
    Finder row(String key) => find.ancestor(of: _key(key), matching: find.byType(FTile)).first;
    await _tap(tester, 'theme-device');
    FHapticFeedback feedback() => FTheme.of(tester.element(_key('settings-device-page'))).hapticFeedback;
    final haptics = row('theme-haptics');
    expect(
      tester.getSize(haptics).height,
      lessThanOrEqualTo(tester.getSize(_key('theme-size')).height + 0.5),
    );
    expectHittable(tester, haptics);
    expect(tester.getRect(_key('theme-haptics')).top, greaterThanOrEqualTo(tester.getRect(haptics).top));
    expect(tester.getRect(_key('theme-haptics')).bottom, lessThanOrEqualTo(tester.getRect(haptics).bottom));
    final on = feedback();
    await tester.tap(find.descendant(of: haptics, matching: find.text('Haptic Feedback')));
    await tester.pumpAndSettle();
    final off = feedback();
    expect(off, isNot(on), reason: 'off: the theme’s are none');
    await tester.tap(_key('theme-haptics'));
    await tester.pumpAndSettle();
    expect(feedback(), isNot(off), reason: 'a tap on the switch itself');
    await closeApp(tester);
  });
}
