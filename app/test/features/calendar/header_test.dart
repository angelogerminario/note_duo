// The Calendar's header in a narrow window: the month's name first; and the view covered by the
// open month.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/calendar/covered_view.dart';

import '../../layout_rules.dart';
import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('a narrow page keeps the month whole and lets ‹ › go', (tester) async {
    await pumpCalendar(tester, size: const Size(834, 1112));
    expect(key('calendar-side'), findsOneWidget);
    await press(tester, key('tab-month'));
    final title = inPage(find.text('November 2026'));
    expect(title, findsOneWidget);
    expect(key('back'), findsNothing);
    expect(key('forward'), findsNothing);
    for (final k in ['today', 'view-tabs', 'add']) {
      expect(tester.getRect(key(k)).overlaps(tester.getRect(title)), isFalse, reason: k);
      expectOnScreen(tester, key(k));
    }
  });

  testWidgets('Week · Month stands in the middle of its row', (tester) async {
    await pumpCalendar(tester, size: wide);
    final bar = find.descendant(of: key('view-tabs'), matching: find.byType(FTabs));
    expect(tester.getCenter(bar).dy, moreOrLessEquals(tester.getCenter(key('add')).dy, epsilon: 1));
    expect(
      tester.getCenter(key('tab-month')).dy,
      moreOrLessEquals(
        tester.getCenter(find.descendant(of: key('today'), matching: find.text('Today'))).dy,
        epsilon: 1.5,
      ),
    );
  });

  testWidgets('with room ‹ › turn the months', (tester) async {
    await pumpCalendar(tester, size: wide);
    await press(tester, key('tab-month'));
    await press(tester, key('forward'));
    expect(inPage(find.text('December 2026')), findsOneWidget);
    await press(tester, key('back'));
    expect(inPage(find.text('November 2026')), findsOneWidget);
  });

  testWidgets('the view under the open month has the page’s own background', (tester) async {
    await pumpCalendar(tester, size: wide);
    await press(tester, key('tab-month'));
    final page = find.descendant(
      of: find.byType(CoveredView),
      matching: find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == tester.element(find.byType(CoveredView)).theme.colors.background,
      ),
    );
    expect(page, findsWidgets);
  });
}
