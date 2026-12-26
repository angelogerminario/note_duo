// The side columns reach the bottom of the screen (a band at the sidebar's bottom, the colour
// of its background, cut the list short): their lists run under the home indicator and keep
// room at their end, so the last row still comes up above it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// An iPhone's screen and its home indicator's safe area.
const screen = Size(393, 852);
const homeIndicator = 34.0;

Future<void> homeIndicatorShown(WidgetTester tester) async {
  tester.view.padding = FakeViewPadding(top: 59 * 2, bottom: homeIndicator * 2);
  await tester.pumpAndSettle();
}

/// Scrolls the list [list] holds to its end.
Future<void> toEnd(WidgetTester tester, Finder list) async {
  final position = tester
      .state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first)
      .position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
}

void main() {
  String two(int i) => i.toString().padLeft(2, '0');

  // A phone has no sidebar column or drawer on Notes (Home is its page, internal 1179): an
  // iPad's column, the bar of screens at its foot.
  testWidgets('the sidebar\'s list runs to the bottom edge; its last row comes up above the indicator', (
    tester,
  ) async {
    const ipad = Size(1024, 768);
    final notes = {for (var i = 1; i <= 40; i++) 'Note ${two(i)}.md': 'Text $i'};
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: ipad);
    await homeIndicatorShown(tester);
    final list = find.byKey(const Key('sidebar-list'));
    expect(tester.getRect(list).bottom, ipad.height, reason: 'no band under the list');
    await toEnd(tester, list);
    final last = tester.getRect(find.byKey(const ValueKey('sidebar-file-Note 40.md')));
    expect(last.bottom, lessThanOrEqualTo(ipad.height - homeIndicator));
    expect(last.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const Key('screen-bar'))).top));
    await closeApp(tester);
  });

  testWidgets('the inspector\'s outline too', (tester) async {
    final headings = [for (var i = 1; i <= 40; i++) '## Heading ${two(i)}\n\nText.\n'].join('\n');
    await pumpNoteDuo(tester, await hostWith({'Long.md': headings}), alphaOpen(), size: screen);
    await homeIndicatorShown(tester);
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    await showInspector(tester);
    final outline = find.byKey(const Key('outline-panel'));
    final scroll = find.descendant(of: outline, matching: find.byType(Scrollable)).first;
    expect(tester.getRect(scroll).bottom, screen.height, reason: 'no band under the outline');
    await toEnd(tester, outline);
    expect(tester.getRect(find.text('Heading 40')).bottom, lessThanOrEqualTo(screen.height - homeIndicator));
    await closeApp(tester);
  });
}
