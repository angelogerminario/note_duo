// With room for tabs, a page opened, closed or gone back from glides (internal 1909); a tab picked and
// one moved to the other side don't.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/tab_page.dart';

import 'support.dart';

void main() {
  int pages(WidgetTester tester) => tester.widgetList(find.byType(TabPage, skipOffstage: false)).length;

  /// Whether two pages are drawn a moment after [act], one leaving; the page settled after.
  Future<bool> glides(WidgetTester tester, void Function() act) async {
    act();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final two = pages(tester) == 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(pages(tester), 1, reason: 'the one left is gone');
    return two;
  }

  testWidgets('opened, back, a new tab and closed: it glides; a tab picked: at once', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': 'One.', 'Plan.md': 'Two.'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    final tabs = tabsOf(tester);
    expect(await glides(tester, () => tabs.open(note('Ideas.md'))), isTrue, reason: 'from Home');
    expect(pageTitle(tester), 'Ideas');
    expect(await glides(tester, tabs.goBack), isTrue);
    expect(await glides(tester, tabs.goForward), isTrue);
    expect(await glides(tester, () => tabs.open(note('Plan.md'), newTab: true)), isTrue, reason: 'a new tab');
    final [first, second] = [for (final t in workspaceOf(tester).allTabs) t.id];
    expect(await glides(tester, () => tabs.activate(first)), isFalse, reason: 'a tab picked');
    expect(await glides(tester, () => tabs.activate(second)), isFalse);
    expect(await glides(tester, () => tabs.close(second)), isTrue, reason: 'closed');
    expect(pageTitle(tester), 'Ideas');
    await closeApp(tester);
  });

  testWidgets('a tab just opened and moved to the other side: each page once', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': 'One.', 'Plan.md': 'Two.'}),
      alphaOpen(),
      size: const Size(1400, 800),
    );
    final tabs = tabsOf(tester)..open(note('Ideas.md'));
    await tester.pumpAndSettle();
    tabs.open(note('Plan.md'), newTab: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    tabs.splitOff(workspaceOf(tester).activeTab.id, right: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(pages(tester), 2);
    await closeApp(tester);
  });
}
