// What can be changed on a theme, all in Settings › Appearance and the pages under it: a change is used
// at once, with Undo; the colours, light and dark apart; one that is hard to
// read mended. Mock files in memory.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/color_page.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

import '../../appearance/themes_support.dart';
import '../../layout_rules.dart';
import '../../shell/support.dart';

const _wide = Size(1200, 860), _phone = Size(393, 852);

/// The dot of a colour of one's own, the last: rose is there only for who has it.
final _custom = AccentColor.values.length - 2;

Future<void> _open(WidgetTester tester, {Size size = _wide}) => openThemes(tester, size: size);

/// ‹, in the bar of the page or of the phone's screen.
Future<void> _back(WidgetTester tester) async {
  final wide = key('settings-page-back').evaluate().isNotEmpty;
  await tester.tap(key(wide ? 'settings-page-back' : 'settings-back').hitTestable().last);
  await tester.pumpAndSettle();
}

ThemeOptions _options(WidgetTester tester) => containerOf(tester).read(appearanceProvider);

Future<void> _mode(WidgetTester tester, AppearanceMode mode) async {
  containerOf(tester).read(appearanceProvider.notifier).change((o) => o.copyWith(mode: mode));
  await tester.pumpAndSettle();
}

/// Types [hex] in the colour open and lets it rest.
Future<void> _hex(WidgetTester tester, String hex) async {
  await typeIn(tester, 'theme-color-hex', hex);
  await tester.pump(ColorPage.rest);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('changes stay with their theme; Undo All Changes takes them back', (tester) async {
    await _open(tester);
    expect(key('theme-undo-all'), findsNothing);
    await tapKey(tester, 'theme-accent-${AccentColor.red.index}');
    await tapKey(tester, 'theme-contrast-2');
    await tapKey(tester, 'theme-card-builtin:fjord');
    expect(_options(tester).accent, AccentColor.base);
    expect(_options(tester).contrast, ThemeContrast.high, reason: 'the reader’s, in every theme');
    await tapKey(tester, 'theme-card-default');
    expect(_options(tester).accent, AccentColor.red);
    await tapKey(tester, 'theme-undo-all');
    expect(_options(tester).accent, AccentColor.base);
    await tapKey(tester, 'notice-undo');
    expect(_options(tester).accent, AccentColor.red);
    await closeApp(tester);
  });

  testWidgets('a color, in the mode on screen only: changed says so, hard to read has Fix, and the '
      'theme’s own comes back', (tester) async {
    await _open(tester);
    await _mode(tester, AppearanceMode.dark);
    await tapKey(tester, 'theme-colors');
    await tapKey(tester, 'theme-color-link');
    await _hex(tester, '#00FF00');
    expect((await keptLook(tester))!['custom'], {
      'dark': {'link': '#00FF00'},
    });
    await _back(tester);
    expect(find.descendant(of: key('theme-color-link'), matching: find.text('Changed')), findsOneWidget);
    await tapKey(tester, 'theme-mode-1'); // Light
    expect(find.descendant(of: key('theme-color-link'), matching: find.text('Changed')), findsNothing);

    await tapKey(tester, 'theme-color-link');
    await _hex(tester, '#EEEEEE');
    await tapKey(tester, 'theme-fix-link');
    final light = _options(tester).custom.colors(ThemeBrightness.light)['link']!;
    expect(light, isNot(0xFFEEEEEE));
    expect(key('theme-fix-link'), findsNothing);
    await tapKey(tester, 'theme-color-own');
    expect(_options(tester).custom.colors(ThemeBrightness.light), isEmpty);
    await _back(tester);
    await _back(tester);
    expect(find.text('1 changed'), findsNothing, reason: 'light has none');
    await closeApp(tester);
  });

  testWidgets('an accent of one’s own, in both modes; Escape goes back a page at a time', (tester) async {
    await _open(tester);
    await tapKey(tester, 'theme-accent-$_custom');
    await _hex(tester, '#0F766E');
    expect((_options(tester).accent, _options(tester).accentColor), (AccentColor.custom, 0xFF0F766E));
    await press(tester, LogicalKeyboardKey.escape);
    expect(key('theme-color-hex'), findsNothing);
    expect(key('settings-colors-page'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(key('settings-appearance-page'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the fonts and the text’s size reach the note', (tester) async {
    await _open(tester);
    await tapKey(tester, 'theme-text');
    await tapKey(tester, 'theme-note-font');
    await tapKey(tester, 'theme-note-font-Lora');
    await tapKey(tester, 'theme-line-spacing-3');
    await tapKey(tester, 'theme-app-font');
    await tapKey(tester, 'theme-app-font-Outfit');
    final panel = tester.element(key('settings-text-page'));
    expect(panel.tokens.editor.body.fontFamily, 'Lora');
    expect(panel.tokens.editor.body.height, 1.8);
    expect(FTheme.of(panel).typography.body.md.fontFamily, 'Outfit');
    await closeApp(tester);
  });

  testWidgets('a phone: a page over the page, Back goes one back', (tester) async {
    await _open(tester, size: _phone);
    await tapKey(tester, 'theme-colors');
    await tapKey(tester, 'theme-color-link');
    expect(find.text('Links').hitTestable(), findsOneWidget, reason: 'the colour’s name is the title');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key('settings-colors-page').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key('settings-appearance-page').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  for (final (name, size) in [
    ('a phone', _phone),
    ('a window', _wide),
    ('an unfolded phone', Size(820, 700)),
  ]) {
    testWidgets('$name: every control can be reached and hit', (tester) async {
      await _open(tester, size: size);
      Future<void> check(List<String> ids) async {
        for (final id in ids) {
          await tester.ensureVisible(key(id));
          await tester.pumpAndSettle();
          expectOnScreen(tester, key(id), reason: id);
          expectHittable(tester, key(id));
        }
      }

      await check(['theme-accent', 'theme-contrast', 'theme-roundness', 'theme-text', 'theme-colors']);
      await tapKey(tester, 'theme-text');
      await check(['theme-note-font', 'theme-line-spacing', 'theme-code-font']);
      await _back(tester);
      await tapKey(tester, 'theme-colors');
      await check(['theme-color-background', 'theme-color-callout.tip']);
      await closeApp(tester);
    });
  }
}
