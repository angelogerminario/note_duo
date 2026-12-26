// Folding and unfolding the Duo as width changes across the breakpoint: the sidebar moves between
// under the page and beside it while the tab, its page (the same state) and the block first in
// view stay; the regular column folds away by button, key and drag; iPad Split View and Slide Over
// widths are compact.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/view/block_line.dart';
import 'package:note_duo/editor/view/editor_page.dart';
import 'package:note_duo/shell/tab_page.dart';

import 'support.dart';

const folded = Size(461, 1000); // the Duo folded
const unfolded = Size(951, 1000); // the Duo open

void main() {
  final long = [for (var i = 1; i <= 200; i++) 'Paragraph $i.'].join('\n\n');
  final notes = {'Long.md': long, 'Ideas.md': '# Ideas'};
  final sidebar = find.byKey(const Key('sidebar'));
  final home = find.byKey(const Key('home-page'));
  final page = find.byKey(const Key('tab-back')); // the page header (a phone's floating ‹)
  final column = find.byKey(const ValueKey('sidebar-column'));

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
  }

  ScrollPosition scroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(of: find.byKey(const Key('note-view')), matching: find.byType(Scrollable)),
      )
      .position;

  /// The first block whose top is in view: where it starts in the file, its top below the page's
  /// top inset (a phone's page runs under its buttons; a wide one is under the editing toolbar).
  (int, double) firstInView(WidgetTester tester) {
    final page = find.byType(EditorPage);
    final view = tester.getTopLeft(page).dy, inset = MediaQuery.paddingOf(tester.element(page)).top;
    final tops = [
      for (final b in find.byType(BlockLine).evaluate())
        (
          (b.widget as BlockLine).block.start,
          (b.renderObject! as RenderBox).localToGlobal(Offset.zero).dy - view - inset,
        ),
    ].where((b) => b.$2 >= -0.5).toList()..sort((a, b) => a.$2.compareTo(b.$2));
    return tops.first;
  }

  testWidgets('unfolding puts the sidebar beside the same page, at the same place', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: folded);
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('note-view')), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(scroll(tester).pixels, greaterThan(1000));
    // The same block stays where it is (internal 334), though a phone's page has the note's
    // title above the blocks and a regular one doesn't: the offset changes by as much.
    final place = firstInView(tester);
    final pageState = tester.state(find.byType(TabPage));
    expect(column, findsNothing);
    expect(sidebar, findsNothing);

    await resize(tester, unfolded);
    expect(column, findsOneWidget);
    expect(sidebar, findsOneWidget);
    expect(page.hitTestable(), findsOneWidget);
    expect(tester.getRect(sidebar).right, lessThanOrEqualTo(tester.getRect(page).left));
    expect(tester.state(find.byType(TabPage)), same(pageState));
    expect(firstInView(tester), place);
    expect(pageTitle(tester), 'Long');

    await resize(tester, folded);
    expect(column, findsNothing);
    expect(sidebar, findsNothing, reason: 'folding shows the page');
    expect(page.hitTestable(), findsOneWidget);
    expect(tester.state(find.byType(TabPage)), same(pageState));
    expect(firstInView(tester), place);
    await closeApp(tester);
  });

  testWidgets('unfolding from Home, a phone’s sidebar page: the sidebar beside the page', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: folded);
    expect(home.hitTestable(), findsOneWidget);
    expect(sidebar, findsNothing, reason: 'no drawer on a phone’s Notes (internal 1179)');
    await resize(tester, unfolded);
    expect(sidebar, findsOneWidget);
    expect(home.hitTestable(), findsOneWidget);
    expect(tester.getSize(column).width, greaterThan(100));
    await closeApp(tester);
  });

  testWidgets('the column folds away by button and ⌃⌘S, and stays so across a fold', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: unfolded);
    final open = tester.getSize(column).width;
    expect(open, greaterThan(100));
    final pageLeft = tester.getRect(home).left;

    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, 0);
    expect(tester.getRect(home).left, lessThan(pageLeft - 100));
    expect(find.byKey(const Key('open-vaults')).hitTestable(), findsNothing);

    await resize(tester, folded);
    await resize(tester, unfolded);
    expect(tester.getSize(column).width, 0);

    await press(tester, LogicalKeyboardKey.keyS, meta: true, control: true);
    expect(tester.getSize(column).width, open);
    // In a regular window, opening a page leaves the column where it is.
    await tester.tap(sidebarRow('sidebar-file-Ideas.md'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Ideas');
    expect(tester.getSize(column).width, open);
    await closeApp(tester);
  });

  testWidgets('the column resizes by its edge and folds away dragged past its narrowest', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: unfolded);
    final open = tester.getSize(column).width;
    await tester.timedDragFrom(Offset(open, 500), const Offset(60, 0), const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, closeTo(open + 60, 1));

    await tester.timedDragFrom(Offset(open + 60, 500), Offset(-open, 0), const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, 0);
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, closeTo(open + 60, 1), reason: 'it opens as wide as it was');
    await closeApp(tester);
  });

  group('dragged past its narrowest, the column follows, squished', () {
    late TestGesture drag;
    var finger = 0.0;
    // The finger to [x] in frames (the drag starts past the touch slop: the column lags a little).
    Future<void> to(WidgetTester tester, double x) async {
      final from = finger;
      for (var i = 1; i <= 8; i++) {
        await drag.moveTo(Offset(finger = from + (x - from) * i / 8, 500));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 200)); // its fade
    }

    double width(WidgetTester tester) => tester.getSize(column).width;
    double fade(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(find.descendant(of: column, matching: find.byType(AnimatedOpacity)).first)
        .opacity;

    Future<double> start(WidgetTester tester) async {
      await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: unfolded);
      finger = width(tester);
      drag = await tester.startGesture(Offset(finger, 500));
      return tester.element(column).tokens.metrics.sidebarMinWidth;
    }

    testWidgets('let go near its edge, it runs on to it and folds away', (tester) async {
      final least = await start(tester);
      await to(tester, least * 0.75);
      expect(width(tester), inExclusiveRange(least / 2, least), reason: 'with the finger, not snapped');
      expect(fade(tester), inExclusiveRange(0.35, 1), reason: 'fading as it narrows');
      await to(tester, least / 4);
      expect(width(tester), inExclusiveRange(0, least / 2));
      expect(fade(tester), 0.35, reason: 'about to fold away');

      final letGo = width(tester);
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(width(tester), inExclusiveRange(0, letGo), reason: 'running on to its edge');
      await tester.pumpAndSettle();
      expect(width(tester), 0);
      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
      expect(width(tester), greaterThan(least), reason: 'it opens as wide as before the drag');
      expect(fade(tester), 1);
      await closeApp(tester);
    });

    testWidgets('let go before, it goes back; dragged back out, it follows', (tester) async {
      final least = await start(tester);
      await to(tester, least / 4);
      await to(tester, least * 0.75);
      expect(width(tester), inExclusiveRange(least / 2, least), reason: 'back out with the finger');
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(width(tester), lessThan(least), reason: 'on its way back');
      await tester.pumpAndSettle();
      expect(width(tester), closeTo(least, 0.5), reason: 'at its least width');
      expect(fade(tester), 1);

      drag = await tester.startGesture(Offset(finger = width(tester), 500));
      await to(tester, least + 60);
      expect(width(tester), greaterThan(least + 30), reason: 'wider with the finger');
      await drag.up();
      await tester.pumpAndSettle();
      await closeApp(tester);
    });

    testWidgets('folded away, dragged back out of its edge, it opens with the finger', (tester) async {
      final least = await start(tester);
      await to(tester, 0);
      await drag.up();
      await tester.pumpAndSettle();
      expect(width(tester), 0);

      drag = await tester.startGesture(Offset(finger = 2, 500));
      await to(tester, least * 0.75);
      expect(width(tester), inExclusiveRange(least / 2, least), reason: 'out with the finger');
      await drag.up();
      await tester.pumpAndSettle();
      expect(width(tester), closeTo(least, 0.5), reason: 'open at its least width');
      expect(find.byKey(const Key('toggle-sidebar')), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
      expect(width(tester), 0, reason: 'the shell knows it is open: the button shuts it');
      await closeApp(tester);
    });
  });

  testWidgets('the grip sits in the middle of the column\'s line and drags it too', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: unfolded);
    final open = tester.getSize(column).width;
    // The sidebar's: the inspector's (shut, hidden at the window's right edge) comes after it.
    final grip = find.byType(ResizeThumb).first;
    final at = tester.getCenter(grip);
    expect(at.dx, closeTo(open + 0.5, 0.01), reason: 'on the 1 px line');
    final shell = tester.getRect(find.byKey(const ValueKey('sidebar-column')));
    expect(at.dy, closeTo(shell.center.dy, 1), reason: 'halfway down');
    await tester.timedDragFrom(at, const Offset(40, 0), const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, closeTo(open + 40, 1));
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Opacity>(find.ancestor(of: grip, matching: find.byType(Opacity)).first).opacity,
      0,
      reason: 'hidden on a folded column',
    );
    await closeApp(tester);
  });

  testWidgets('the grip grows while a mouse is on the line or a finger holds it', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: unfolded);
    final grip = find.byType(ResizeThumb).first;
    Size capsule() => tester.getSize(find.descendant(of: grip, matching: find.byType(Container)));
    bool active() => tester.widget<ResizeThumb>(grip).active;
    final rest = capsule();
    expect(active(), isFalse);
    expect(rest.height, greaterThan(40), reason: 'bigger than forui\'s 20');

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 200));
    addTearDown(mouse.removePointer);
    final line = tester.getSize(column).width;
    await mouse.moveTo(Offset(line, 200)); // on the line, far from the grip
    await tester.pumpAndSettle();
    expect(active(), isTrue);
    expect(capsule().height, greaterThan(rest.height));
    expect(capsule().width, greaterThan(rest.width));
    await mouse.moveTo(const Offset(700, 200));
    await tester.pumpAndSettle();
    expect(active(), isFalse);
    expect(capsule(), rest);

    final finger = await tester.startGesture(tester.getCenter(grip));
    await tester.pumpAndSettle();
    expect(active(), isTrue);
    await finger.up();
    await tester.pumpAndSettle();
    expect(active(), isFalse);
    expect(capsule(), rest);
    await closeApp(tester);
  });

  testWidgets('iPad Split View and Slide Over widths are compact; 700 is regular', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(320, 900));
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(column, findsNothing);
    expect(page.hitTestable(), findsOneWidget);
    await resize(tester, const Size(595, 900));
    expect(column, findsNothing);
    await resize(tester, const Size(699, 900));
    expect(column, findsNothing);
    await resize(tester, const Size(700, 900));
    expect(column, findsOneWidget);
    expect(page.hitTestable(), findsOneWidget);
    await closeApp(tester);
  });
}
