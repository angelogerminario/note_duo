// The side you are in and the other one:
// the bar of the side not focused keeps only its path, its tab and bar in no
// accent; the inspector's button is there once, on whichever side you are in, as the sidebar's while
// the sidebar is away.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

import 'split_toolbars_test.dart' show twoSides;
import 'support.dart';

Finder _side(WidgetTester tester, int index) =>
    find.byKey(ValueKey('pane-${workspaceOf(tester).panes[index].id}'));

Finder _in(WidgetTester tester, int side, Finder what) =>
    find.descendant(of: _side(tester, side), matching: what);

const _buttons = ['open-quick-switcher', 'toggle-inspector'];

Color _bar(WidgetTester tester, int side) =>
    tester.widget<ColoredBox>(_in(tester, side, find.byKey(const Key('page-bar')))).color;

void main() {
  testWidgets('only the side you are in has buttons; a press on the other brings its own', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'A.md': '# A', 'B.md': '# B'}),
      alphaOpen(),
      size: const Size(1300, 800),
    );
    await twoSides(tester, note('A.md'), note('B.md'));
    void toolsOn(int side) {
      expect(workspaceOf(tester).focused, side);
      for (final key in _buttons) {
        expect(_in(tester, side, find.byKey(Key(key))).hitTestable(), findsOneWidget, reason: key);
        expect(find.byKey(Key(key)), findsOneWidget, reason: '$key: one in all');
      }
      expect(_in(tester, 1 - side, find.byType(ChromeButton)), findsNothing);
      expect(_in(tester, 1 - side, find.byKey(const Key('crumb-vault'))), findsOneWidget);
      final tokens = tester.element(_side(tester, 0)).tokens;
      expect(_bar(tester, side), tokens.pageBar);
      expect(_bar(tester, 1 - side), tokens.idleTab);
    }

    toolsOn(1);
    // A press on the other side's path goes there and does nothing else (no menu).
    await tester.tap(_in(tester, 0, find.byKey(const Key('crumb-vault'))), warnIfMissed: false);
    await tester.pumpAndSettle();
    toolsOn(0);
    expect(find.byKey(const Key('folder-menu')), findsNothing);

    // Both columns open and shut from the left side, and from the right one.
    for (final side in [0, 1]) {
      tabsOf(tester).focusPane(side);
      await tester.pumpAndSettle();
      for (final key in ['toggle-sidebar', 'toggle-inspector', 'toggle-inspector', 'toggle-sidebar']) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }
      toolsOn(side);
      final toggle = find.byKey(const Key('toggle-sidebar'));
      expect(toggle, findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(_in(tester, side, toggle).hitTestable(), findsOneWidget, reason: 'the sidebar away');
      expect(toggle, findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }
    await closeApp(tester);
  });

  test('the other side’s colours: no accent, whatever the accent is', () {
    for (final brightness in Brightness.values) {
      DuoTokens tokens(AccentColor accent) {
        final options = ThemeOptions(accent: accent);
        final doc = resolveTheme(options, const VaultThemes());
        return DuoTokens(appTheme(options, brightness, TargetPlatform.macOS, doc: doc), look: doc);
      }

      final red = tokens(AccentColor.red), green = tokens(AccentColor.green);
      expect(red.activeTab, isNot(green.activeTab));
      expect(red.idleTab, green.idleTab);
      expect(red.idleRest, green.idleRest);
      expect(red.idleEdge, green.idleEdge);
      expect(red.idleTab, isNot(red.colors.background), reason: 'still seen on the page');
    }
  });
}
