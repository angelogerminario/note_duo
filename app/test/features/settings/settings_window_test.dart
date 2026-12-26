// Settings as a window inside the app on a big screen: a card over the dimmed app, fixed in
// the middle of the screen, not of its safe area (internal 416), its sidebar narrower than
// the app's columns, closed by × at the bar's end, a click outside or Escape; a screen of
// its own on a phone. Mock files in memory.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/settings/settings_scroll.dart';
import 'package:note_duo/shell/workspace_screen.dart';

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(Key(key));

Future<void> _openSettings(WidgetTester tester) => press(tester, LogicalKeyboardKey.comma, meta: true);

void main() {
  testWidgets('a big screen: a window in the screen\'s middle, fixed, closed by ×, outside or Escape', (
    tester,
  ) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    // A safe area on top only (a status bar, a Mac's title band): not the window's middle.
    tester.view.padding = FakeViewPadding(top: 60 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pump();
    await _openSettings(tester);
    final window = _key('floating-window');
    final rect = tester.getRect(window);
    expect(rect.width, lessThan(1200));
    expect(rect.height, lessThan(800));
    expect(rect.center.dx, moreOrLessEquals(600, epsilon: 1));
    expect(rect.center.dy, moreOrLessEquals(400, epsilon: 1), reason: 'the screen\'s middle');
    expect(
      tester.getSize(_key('settings-sidebar')).width,
      lessThan(240),
      reason: 'narrower than a column (320 here)',
    );
    expect(rect.left, greaterThan(60), reason: 'the app shows around it');
    expect(find.descendant(of: window, matching: _key('settings-sidebar')), findsOneWidget);
    expect(
      find.ancestor(of: window, matching: find.bySemanticsLabel('Settings')),
      findsOneWidget,
      reason: 'the window says what it is',
    );
    final bar = _key('settings-title-bar');
    expect(_key('floating-window-title'), findsNothing, reason: 'Settings draws the window’s bar');
    expect(
      find.descendant(of: bar, matching: find.text('Settings')),
      findsOneWidget,
      reason: 'the title in its bar',
    );
    final pageTitle = find.descendant(of: _key('settings-page-title'), matching: find.text('Vault'));
    expect(pageTitle, findsOneWidget, reason: 'the page’s title in its part of the bar');
    expect(
      tester.getRect(pageTitle).left,
      greaterThan(tester.getRect(_key('settings-sidebar')).right),
      reason: 'over the page, not the sidebar',
    );
    expect(find.descendant(of: bar, matching: _key('floating-window-close')), findsOneWidget);
    expect(tester.getRect(bar).top, rect.top, reason: 'the bar on top');
    expect(
      tester.getRect(_key('settings-vault')).top,
      greaterThan(tester.getRect(bar).bottom),
      reason: 'the page under it',
    );
    expect(_key('settings-back'), findsNothing, reason: 'no app bar in a window');
    expect(find.byType(WorkspaceScreen), findsOneWidget, reason: 'the app stays behind it');

    await tester.drag(bar, const Offset(-50, 20));
    await tester.pumpAndSettle();
    expect(tester.getRect(window), rect, reason: 'a drag doesn\'t move it');

    await tester.tap(_key('floating-window-close'));
    await tester.pumpAndSettle();
    expect(window, findsNothing);

    await _openSettings(tester);
    expect(tester.getRect(window), rect, reason: 'it opens in the middle');
    await tester.tapAt(const Offset(1190, 790));
    await tester.pumpAndSettle();
    expect(window, findsNothing);

    await _openSettings(tester);
    await press(tester, LogicalKeyboardKey.escape);
    expect(window, findsNothing);
    await closeApp(tester);
  });

  testWidgets('a page picked is there at once and takes taps', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    await _openSettings(tester);
    await tester.tap(_key('settings-nav-appearance'));
    await tester.pump();
    expect(_key('settings-vault'), findsNothing);
    expect(
      find.descendant(of: find.byType(SettingsPageScroll), matching: find.byType(Text)).hitTestable(),
      findsWidgets,
    );
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets('an iPad’s Escape closes only what is on top: a menu’s page, the menu, a dialog, a sheet, then '
      'Settings', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    await _openSettings(tester);
    final window = _key('floating-window');
    BuildContext inside() => tester.element(_key('settings-page-title'));
    expect(inside().isTouch, isTrue);
    Future<void> escape() => press(tester, LogicalKeyboardKey.escape);

    unawaited(
      showMenuOverlay(
        context: inside(),
        key: const Key('menu'),
        menu: [
          FItemGroup(
            children: [
              MenuSubmenu(
                title: 'More',
                submenu: [
                  FItemGroup(
                    children: [MenuAction(title: 'Deep', onPress: () {})],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Deep'), findsOneWidget);
    await escape();
    expect(find.text('Deep'), findsNothing);
    expect(find.text('More'), findsOneWidget, reason: 'back in the menu');
    await escape();
    expect(_key('menu'), findsNothing);
    expect(window, findsOneWidget, reason: 'the menu closed, not Settings');

    unawaited(showMessage(inside(), title: 'Said', message: 'Something.'));
    await tester.pumpAndSettle();
    expect(find.text('Said'), findsOneWidget);
    // A menu over the dialog, then the dialog.
    unawaited(
      showMenuOverlay(
        context: tester.element(find.text('Said')),
        key: const Key('menu'),
        menu: [
          FItemGroup(
            children: [MenuAction(title: 'One', onPress: () {})],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await escape();
    expect(_key('menu'), findsNothing);
    expect(find.text('Said'), findsOneWidget);
    await escape();
    expect(find.text('Said'), findsNothing);
    expect(window, findsOneWidget);

    unawaited(showAppSheet<void>(context: inside(), builder: (_) => const Text('A sheet')));
    await tester.pumpAndSettle();
    await escape();
    expect(find.text('A sheet'), findsNothing);
    expect(window, findsOneWidget);

    await escape();
    expect(window, findsNothing);
    await closeApp(tester);
  });

  testWidgets('a phone: a screen of its own', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(400, 800),
    );
    await _openSettings(tester);
    expect(_key('floating-window'), findsNothing);
    expect(_key('settings-back'), findsOneWidget);
    await closeApp(tester);
  });
}
