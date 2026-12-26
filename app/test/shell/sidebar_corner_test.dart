// The sidebar's bottom corner holds the screens' bar alone since Settings became a row of
// Notes' sidebar (internal 1015): the bar centred in a regular window's column. A phone has no
// drawer (Home is the sidebar's page, internal 1179) and no corner, Home's list running clear
// of the bar of screens. The strip the folded Duo keeps stays empty.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/sidebar_corner.dart';

import '../layout_rules.dart';
import 'support.dart';

final settings = find.byKey(const Key('open-settings'));
final bar = find.byKey(const Key('screen-bar'));
final corner = find.byKey(const Key('sidebar-corner'));

/// Puts the screen's safe area at [padding] (points).
Future<void> safeArea(WidgetTester tester, EdgeInsets padding) async {
  final r = tester.view.devicePixelRatio;
  final fake = FakeViewPadding(
    left: padding.left * r,
    top: padding.top * r,
    right: padding.right * r,
    bottom: padding.bottom * r,
  );
  tester.view
    ..padding = fake
    ..viewPadding = fake;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  await tester.pumpAndSettle();
}

void main() {
  String two(int i) => i.toString().padLeft(2, '0');
  final notes = {for (var i = 1; i <= 40; i++) 'Note ${two(i)}.md': 'Text $i'};

  /// Home's own scroll view (a phone's sidebar page).
  Finder homeScroll() =>
      find.descendant(of: find.byKey(const Key('home-page')), matching: find.byType(Scrollable)).first;

  testWidgets('a phone: no drawer, no corner; Home is the sidebar’s page, its list running clear of the '
      'bar of screens; the gear opens Settings', (tester) async {
    const screen = Size(393, 852);
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: screen);
    await safeArea(tester, const EdgeInsets.only(top: 59, bottom: 34));
    expect(corner, findsNothing);
    expect(
      find.byKey(const Key('sidebar-list')),
      findsNothing,
      reason: 'no drawer on a phone (internal 1179)',
    );
    expect(find.byKey(const Key('sidebar-commands')), findsNothing, reason: 'no Commands on a phone');
    expectRoomUnder(tester, find.byKey(const Key('home-page')), bar);

    final position = tester.state<ScrollableState>(homeScroll()).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(sidebarRow('sidebar-file-Note 40.md')).bottom,
      lessThanOrEqualTo(tester.getRect(bar).top),
      reason: 'the last row above the bar',
    );

    position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-root')), findsOneWidget);
  });

  testWidgets('the Duo folded: nothing in the strip iOS keeps on the right; Home’s gear clear of it', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const screen = Size(461, 1000);
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: screen);
    await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 20));
    expect(corner, findsNothing);
    expect(
      tester.getRect(settings).right,
      lessThanOrEqualTo(screen.width - 84),
      reason: 'the gear keeps the safe area',
    );
  });

  testWidgets("a regular window: the bar centred at the bottom of the sidebar's column", (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    final sidebar = tester.getRect(find.byKey(const Key('sidebar')));
    final barRect = tester.getRect(bar);
    expect(barRect.center.dx, moreOrLessEquals(sidebar.center.dx, epsilon: 0.5));
    expectAtBottom(tester, bar);
    expect(corner, findsNothing);
  });

  test('the strip: a safe area on one side only, on iOS', () {
    MediaQueryData media(EdgeInsets padding) => MediaQueryData(viewPadding: padding, padding: padding);
    const ios = TargetPlatform.iOS;
    expect(screenStripOf(media(const EdgeInsets.only(right: 84, bottom: 20)), platform: ios), (
      right: true,
      width: 84.0,
    ));
    expect(screenStripOf(media(const EdgeInsets.only(left: 84)), platform: ios), (right: false, width: 84.0));
    expect(screenStripOf(media(const EdgeInsets.only(top: 59, bottom: 34)), platform: ios), isNull);
    expect(
      screenStripOf(media(const EdgeInsets.symmetric(horizontal: 59)), platform: ios),
      isNull,
      reason: 'an iPhone on its side',
    );
    expect(screenStripOf(media(const EdgeInsets.only(right: 84)), platform: TargetPlatform.macOS), isNull);
  });
}
