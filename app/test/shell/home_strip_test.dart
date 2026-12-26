// Home with room has no bar under its tabs: search is in the tabs' row, the sidebar's button while the
// sidebar is away, ‹ › when there is a page to go to, the inspector's button to close it. A note's
// page keeps its bar. A phone's Home keeps the vault's line at its top.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/strip_tab.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));

const _notes = {'Ideas.md': '# Ideas\n', 'Plan.md': '# Plan\n'};
const _wide = Size(1400, 800);

void main() {
  testWidgets('Home: no page bar, its buttons at the ends of the tabs’ row', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _wide);
    expect(_key('page-bar'), findsNothing);
    final strip = tester.getRect(_key('tab-strip'));
    await tester.tap(_key('toggle-sidebar'));
    await tester.pumpAndSettle();
    expect(_key('sidebar-home').hitTestable(), findsNothing);
    for (final k in ['toggle-sidebar', 'open-quick-switcher']) {
      expect(tester.getRect(_key(k)).center.dy, inInclusiveRange(strip.top, strip.bottom), reason: k);
    }
    expect(
      tester.getRect(_key('toggle-sidebar')).right,
      lessThanOrEqualTo(tester.getRect(find.byType(StripTab)).left),
    );
    expect(
      tester.getRect(_key('open-quick-switcher')).left,
      greaterThan(tester.getRect(_key('tab-new')).right),
    );
    expectClear(tester, _key('toggle-sidebar'), find.byType(StripTab));
    for (final k in ['tab-back', 'tab-forward', 'toggle-inspector']) {
      expect(_key(k), findsNothing, reason: k);
    }

    await tester.tap(_key('toggle-sidebar'));
    await tester.pumpAndSettle();
    expect(_key('sidebar-home').hitTestable(), findsOneWidget);
    await tester.tap(_key('open-quick-switcher'));
    await tester.pumpAndSettle();
    expect(_key('command-field'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('back on Home, › goes to the note again, which has its bar', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _wide);
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    expect(_key('page-bar'), findsOneWidget);
    await tester.tap(_key('tab-back'));
    await tester.pumpAndSettle();
    expect(_key('page-bar'), findsNothing);
    await tester.tap(_key('tab-forward'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, note('Plan.md'));
    await closeApp(tester);
  });

  testWidgets('the inspector left open can be closed on Home', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _wide);
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    await tester.tap(_key('toggle-inspector'));
    await tester.pumpAndSettle();
    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    await tester.tap(_key('toggle-inspector'));
    await tester.pumpAndSettle();
    expect(_key('toggle-inspector'), findsNothing);
    await closeApp(tester);
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(393, 852), 2.0),
    (const Size(720, 1000), 1.5),
    (const Size(1600, 1000), 1.5),
  ]) {
    testWidgets('Home at ${size.width} wide, text at $scale: nothing overflows', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final deep = {..._notes, 'A/B/A name long enough to wrap in a card.md': 'Words. ' * 80};
      await pumpNoteDuo(tester, await hostWith(deep), alphaOpen(), size: size);
      tabsOf(tester).goHome();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (_key('home-new').evaluate().isNotEmpty) {
        expectClear(tester, _key('home-new'), _key('screen-bar'));
        expectClear(tester, _key('home-search'), _key('screen-bar'));
        expectOnScreen(tester, _key('home-new'));
        expectOnScreen(tester, _key('home-search'));
      }
      await closeApp(tester);
    });
  }

  testWidgets('a phone’s Home: the vault’s line stays at the top as the page scrolls under it', (
    tester,
  ) async {
    final many = {for (var i = 0; i < 60; i++) 'Note $i.md': '# $i\n'};
    await pumpNoteDuo(tester, await hostWith(many), alphaOpen(), size: const Size(393, 852));
    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    final line = tester.getRect(_key('vault-row'));
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: _key('home-page'), matching: find.byType(Scrollable)).first,
        )
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('vault-row')), line);
    expect(
      tester.getRect(_key('home-page')).top,
      greaterThanOrEqualTo(line.bottom),
      reason: 'nothing behind it',
    );
    expectHittable(tester, _key('open-settings'));
    await tester.tap(_key('open-vaults'));
    await tester.pumpAndSettle();
    expect(_key('vault-add'), findsOneWidget);
    await closeApp(tester);
  });
}
