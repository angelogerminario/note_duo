// A sidebar section's words in place of rows (SidebarHint, internal 1166) start at the same place
// in every screen's sidebar: To-do's lists, the Calendar's Subscriptions.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _wide = Size(1100, 800);

Future<void> _go(WidgetTester tester, String screen) async {
  await tester.tap(find.byKey(Key('nav-$screen')));
  // The Calendar never settles (kalender's clock): frames.
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// How far [text] starts from the sidebar's edge.
double _inset(WidgetTester tester, String text) {
  final hint = find.text(text, skipOffstage: false);
  expect(hint, findsOneWidget, reason: text);
  return tester.getRect(hint).left - tester.getRect(find.byKey(const Key('sidebar'))).left;
}

void main() {
  testWidgets("a section's hint starts where the others' do, on every screen", (tester) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': '# Plan\n'}), alphaOpen(), size: _wide);
    await _go(tester, 'todo');
    final lists = _inset(tester, 'No lists');
    await _go(tester, 'calendar');
    // Its calendars are folded under one title until opened.
    await tester.tap(find.byKey(const Key('side-all-header')));
    await tester.pump(const Duration(milliseconds: 600));
    final subscriptions = find.text('No subscriptions', skipOffstage: false);
    await tester.scrollUntilVisible(
      subscriptions,
      200,
      scrollable: find
          .descendant(of: find.byKey(const Key('calendar-side')), matching: find.byType(Scrollable))
          .first,
    );
    expect(_inset(tester, 'No subscriptions'), lists);
  });
}
