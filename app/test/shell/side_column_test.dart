// The side columns' slide: the page fills the room left at each frame, so nothing in it jumps as the
// slide ends; the side is never laid out again; a second press turns it round from where it is.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/shell/side_column.dart';

/// Counts its layouts, once for each: laid out again only when its room changes (or it asks).
class _Counted extends SingleChildRenderObjectWidget {
  const _Counted(this.log, {super.key, super.child});

  final List<double> log;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCounted(log);
}

class _RenderCounted extends RenderProxyBox {
  _RenderCounted(this.log);

  final List<double> log;

  @override
  void performLayout() {
    super.performLayout();
    log.add(size.width);
  }
}

void main() {
  const window = 1000.0;
  final page = <double>[], side = <double>[];
  const pageKey = Key('page'), sideKey = Key('side'), columnKey = Key('left');
  late SideColumnController left, right;

  Future<void> show(WidgetTester tester, {bool leftOpen = false, bool rightOpen = false}) async {
    left = SideColumnController(300, vsync: const TestVSync(), collapsed: !leftOpen);
    right = SideColumnController(260, vsync: const TestVSync(), collapsed: !rightOpen);
    addTearDown(left.dispose);
    addTearDown(right.dispose);
    tester.view.physicalSize = const Size(window, 600) * tester.view.devicePixelRatio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FBasicTheme(
        data: appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.macOS),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SideColumns(
            leading: SideColumn(
              key: columnKey,
              column: left,
              minWidth: 200,
              onDragged: (_) {},
              side: _Counted(side, key: sideKey),
            ),
            trailing: SideColumn(
              key: const Key('right'),
              column: right,
              minWidth: 200,
              onDragged: (_) {},
              side: const SizedBox.expand(),
            ),
            main: _Counted(page, key: pageKey, child: const SizedBox.expand()),
          ),
        ),
      ),
    );
    page.clear();
    side.clear();
  }

  /// Pumps the slide's frames to its end: on each the page is just the room between the columns.
  Future<int> slide(WidgetTester tester) async {
    var frames = 0;
    void fills() {
      final rect = tester.getRect(find.byKey(pageKey));
      expect((rect.left, rect.right), (left.beside, window - right.beside), reason: 'frame $frames');
    }

    await tester.pump();
    for (; left.moving || right.moving; frames++) {
      fills();
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump();
    fills();
    return frames;
  }

  testWidgets('opening and closing, the page fills the room left; the side isn’t laid out', (tester) async {
    await show(tester);
    left.show(true, animate: true);
    expect(await slide(tester), greaterThan(5), reason: 'it slides');
    expect(page.last, window - 301);
    expect(page, orderedEquals(<double>[...page]..sort((a, b) => b.compareTo(a))), reason: 'one way');
    expect(tester.getSize(find.byKey(columnKey)).width, 300);
    left.show(false, animate: true);
    await slide(tester);
    expect(page.last, window);
    expect(side, isEmpty);
  });

  testWidgets('a second press turns it round from where it is', (tester) async {
    await show(tester);
    left.show(true, animate: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 48));
    final half = left.value;
    expect(half, inExclusiveRange(0, 300));
    left.show(false, animate: true);
    expect(left.value, half);
    await slide(tester);
    expect(left.value, 0);
  });

  testWidgets('squished by a drag and let go, it goes back with the page beside it, its button never '
      'gone', (tester) async {
    await show(tester, leftOpen: true);
    final beside = <bool>[];
    left.settled.addListener(() => beside.add(left.settled.value));
    left.dragTo(130, minWidth: 200);
    await tester.pump();
    left.letGo(minWidth: 200, animate: true);
    expect(await slide(tester), greaterThan(5));
    expect(left.value, 200);
    expect(beside, isEmpty);
  });

  testWidgets('the right column stays put as the left one slides; both at once', (tester) async {
    await show(tester, rightOpen: true);
    final column = find.byKey(const Key('right')), at = tester.getRect(column);
    left.show(true, animate: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 48));
    expect(tester.getRect(column), at);
    await slide(tester);
    expect(page.last, window - 301 - 261);
    left.show(false, animate: true);
    right.show(false, animate: true);
    await slide(tester);
    expect(page.last, window);
  });

  testWidgets('without motion it is there at once', (tester) async {
    await show(tester);
    left.show(true, animate: false);
    await tester.pump();
    expect(left.value, 300);
    expect(page, [window - 301]);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
