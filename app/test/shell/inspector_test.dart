// The inspector: the right side's panel with the note's outline, like the sidebar on the left:
// a drawer over the page on a phone (an edge swipe or the header button pulls it out, a
// heading picked brings the page back), a column beside the page when regular.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  final filler = 'A line.\n\n' * 60;
  final notes = {'Long.md': '# Top\n\n$filler## Bottom\n\nEnd\n', 'Ideas.md': 'No headings'};
  final inspector = find.byKey(const Key('inspector'));
  final page = find.byKey(const Key('tab-back')); // the page header
  final column = find.byKey(const ValueKey('inspector-column'));

  testWidgets('compact: the button and a right-edge swipe reveal it; a heading brings the page back', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(400, 800));
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    expect(inspector, findsNothing);
    await showInspector(tester);
    expect(inspector, findsOneWidget);
    expect(page.hitTestable(), findsNothing);
    await tester.tap(find.text('Bottom'));
    await tester.pumpAndSettle();
    expect(page.hitTestable(), findsOneWidget);
    expect(inspector, findsNothing);

    await tester.timedDragFrom(const Offset(396, 500), const Offset(-300, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(inspector, findsOneWidget, reason: 'a swipe from the right edge');
    await tester.timedDragFrom(const Offset(4, 500), const Offset(300, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(page.hitTestable(), findsOneWidget, reason: 'and back from its left edge');
    expect(inspector, findsNothing);
    await closeApp(tester);
  });

  testWidgets('regular: a column right of the page, beside the sidebar; other pages have none', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, 0);
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, greaterThan(200));
    expect(find.byKey(const Key('sidebar')), findsOneWidget);
    expect(tester.getRect(inspector).left, greaterThan(tester.getRect(page).right));
    expect(find.byKey(const Key('close-inspector')), findsNothing, reason: 'only the page header toggles it');
    await tester.tap(find.text('Bottom'));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, greaterThan(200), reason: 'it stays open');
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.text('No headings in this note'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, 0);
    await closeApp(tester);
  });
}
