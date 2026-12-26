// The regular window's side columns slide open and shut (the page follows, as a Mac split
// view's does), and a window without room for both shows one at a time: opening one folds
// the other away (ShellMetrics.fitsBothColumns). Reduce Motion snaps them.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:note_duo/shell/app_screen.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/shell/strip_tab.dart';

import 'support.dart';

void main() {
  final notes = {'Long.md': '# Top\n\n${'A line.\n\n' * 40}## Bottom\n', 'Ideas.md': '# Ideas'};
  Finder column(String key) => find.byKey(ValueKey('$key-column'));
  double width(WidgetTester tester, String key) => tester.getSize(column(key)).width;

  testWidgets('a column slides open and shut; its content keeps its width meanwhile', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    final open = width(tester, 'sidebar');
    final content = tester.getSize(find.byKey(const Key('sidebar'))).width;

    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(width(tester, 'sidebar'), allOf(greaterThan(0), lessThan(open)));
    expect(tester.getSize(find.byKey(const Key('sidebar'))).width, content);
    await tester.pumpAndSettle();
    expect(width(tester, 'sidebar'), 0);

    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(width(tester, 'sidebar'), allOf(greaterThan(0), lessThan(open)));
    await tester.pumpAndSettle();
    expect(width(tester, 'sidebar'), open);

    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(width(tester, 'inspector'), greaterThan(0));
    await tester.pumpAndSettle();
    expect(width(tester, 'inspector'), greaterThan(200));
    expect(width(tester, 'sidebar'), open, reason: 'a wide window has room for both');
    await closeApp(tester);
  });

  for (final (where, note) in [('a note', note('Long.md')), ('Home', null)]) {
    testWidgets('on $where, sliding, what is at the page’s edges stays there, with no jump: only the '
        'sidebar’s button comes and goes', (tester) async {
      await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
      if (note != null) tabsOf(tester).open(note);
      await tester.pumpAndSettle();
      final start = [
        if (note != null) find.byKey(const Key('tab-back')),
        find.descendant(of: find.byKey(const Key('tab-strip')), matching: find.byType(StripTab)).first,
      ];
      final end = find.byKey(const Key('open-quick-switcher'));
      double fromEdge(Finder f) => tester.getRect(f).left - tester.getRect(column('sidebar')).right;
      double rightEdge() => tester.getRect(column('inspector')).left;
      final endFrom = rightEdge() - tester.getRect(end).right;
      final button = tester.getSize(find.byKey(const Key('toggle-sidebar'))).width;
      final from = [for (final f in start) fromEdge(f)];
      void slide(bool shown) => shown
          ? containerOf(tester).read(shellProvider.notifier).toggleSidebar()
          : containerOf(tester).read(shellProvider.notifier).toggleInspector();
      for (final sidebar in [
        true,
        true,
        if (note != null) ...[false, false],
      ]) {
        var last = [for (final f in start) fromEdge(f)], edge = tester.getRect(column('sidebar')).right;
        slide(sidebar);
        await tester.pump();
        for (var frame = 0; frame < 24; frame++) {
          final moved = (tester.getRect(column('sidebar')).right - edge).abs();
          edge = tester.getRect(column('sidebar')).right;
          final now = [for (final f in start) fromEdge(f)];
          for (final (i, x) in now.indexed) {
            expect((x - last[i]).abs(), lessThanOrEqualTo(moved + 1.5), reason: 'no jump, frame $frame');
            expect(x, inInclusiveRange(from[i] - 1.5, from[i] + button + 1.5));
          }
          last = now;
          if (!sidebar && note != null) {
            expect(rightEdge() - tester.getRect(end).right, moreOrLessEquals(endFrom, epsilon: 1.5));
          }
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
      }
      expect([for (final f in start) fromEdge(f)], [for (final x in from) moreOrLessEquals(x, epsilon: 1.5)]);
      await closeApp(tester);
    });
  }

  testWidgets('on the unfolded Duo a note’s title and its toolbar follow the sidebar, with no jump', (
    tester,
  ) async {
    const duo = Size(951, 669);
    tester.view.display.size = duo * 2;
    addTearDown(tester.view.display.reset);
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: duo);
    tester.view.padding = const FakeViewPadding(top: 48, right: 68);
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    final parts = {
      for (final key in const [
        Key('note-heading-title'),
        Key('tab-back'),
        ValueKey('toolbar Heading'),
        ValueKey('toolbar Undo'),
      ])
        key: find.byKey(key),
    };
    Map<Key, double> places() => {
      for (final MapEntry(:key, value: finder) in parts.entries) key: tester.getRect(finder).left,
    };
    // What comes or goes at the page's edge (the sidebar's button, room for the screen's corner).
    const room = 60.0;
    Future<void> follows(String what) async {
      var last = places(), edge = tester.getRect(column('sidebar')).right;
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        final moved = (tester.getRect(column('sidebar')).right - edge).abs();
        edge = tester.getRect(column('sidebar')).right;
        final now = places();
        for (final key in now.keys) {
          expect((now[key]! - last[key]!).abs(), lessThanOrEqualTo(moved + 12), reason: '$what $key $frame');
        }
        expect(now[const Key('tab-back')]! - edge, inInclusiveRange(0, room + 16), reason: '$what $frame');
        last = now;
      }
      await tester.pumpAndSettle();
      for (final MapEntry(:key, :value) in places().entries) {
        expect(value, moreOrLessEquals(last[key]!, epsilon: 3), reason: '$what $key at the end');
      }
    }

    final drag = await tester.startGesture(Offset(tester.getRect(column('sidebar')).right, 300));
    for (var i = 0; i < 11; i++) {
      await drag.moveBy(const Offset(-14, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await follows('let go');
    for (final what in ['shut', 'opened']) {
      containerOf(tester).read(shellProvider.notifier).toggleSidebar();
      await follows(what);
    }
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the sidebar’s button: one on screen, in the sidebar while it is open, else in the page’s '
      'bar', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const Key('toggle-sidebar'));
    Finder within(Key key) => find.descendant(of: find.byKey(key), matching: toggle);
    for (final screen in AppScreen.values) {
      containerOf(tester).read(appScreenProvider.notifier).go(screen);
      await tester.pumpAndSettle();
      expect(toggle.hitTestable(), findsOneWidget, reason: '$screen');
      expect(within(const ValueKey('sidebar-column')), findsOneWidget);
      await tester.tap(toggle.hitTestable());
      await tester.pumpAndSettle();
      expect(toggle.hitTestable(), findsOneWidget, reason: '$screen, the sidebar away');
      expect(within(const ValueKey('sidebar-column')), findsNothing);
      await tester.tap(toggle.hitTestable());
      await tester.pumpAndSettle();
      expect(width(tester, 'sidebar'), greaterThan(200));
    }
    await closeApp(tester);
  });

  testWidgets('without room for both, opening one folds the other away', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(900, 800));
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    final open = width(tester, 'sidebar');
    expect(open, greaterThan(200));

    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    expect((width(tester, 'sidebar'), width(tester, 'inspector') > 200), (0, true));
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect((width(tester, 'sidebar'), width(tester, 'inspector')), (open, 0));

    // Widened, both may be open; narrowed again, the inspector gives way.
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1200, 800) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect((width(tester, 'sidebar') > 200, width(tester, 'inspector') > 200), (true, true));
    tester.view.physicalSize = const Size(900, 800) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect((width(tester, 'sidebar') > 200, width(tester, 'inspector')), (true, 0));
    await closeApp(tester);
  });

  testWidgets('Reduce Motion: a column opens and shuts at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pump();
    expect(width(tester, 'sidebar'), 0);
    await closeApp(tester);
  });
}
