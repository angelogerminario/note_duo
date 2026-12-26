// ReflowGrid: masonry and grid places, the columns that fit, a new place at once, equal cells in
// the grid; each child its own semantics node, keeping its state when the order changes (internal
// 603).
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _grid(double width, ReflowMode mode) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width,
      child: ReflowGrid(
        mode: mode,
        minColumnWidth: 100,
        gap: 10,
        children: [
          for (final (i, h) in const [50.0, 80.0, 30.0, 60.0].indexed) SizedBox(key: ValueKey(i), height: h),
        ],
      ),
    ),
  ),
);

void main() {
  test('columns: as many of the least width as fit, one at least', () {
    expect(reflowColumns(330, 100, 10), 3);
    expect(reflowColumns(319, 100, 10), 2);
    expect(reflowColumns(40, 100, 10), 1);
  });

  test('masonry: each in the shortest column so far, the first of equal ones', () {
    final p = masonryPlaces([50, 80, 30, 60], columns: 2, columnWidth: 100, gap: 10);
    expect(p.offsets, const [Offset(0, 0), Offset(110, 0), Offset(0, 60), Offset(110, 90)]);
    expect(p.height, 150);
  });

  test('grid: row by row, cells of one height', () {
    final p = gridPlaces(5, columns: 2, columnWidth: 100, cellHeight: 40, gap: 10);
    expect(p.offsets.last, const Offset(0, 100));
    expect(p.height, 140);
    expect(gridPlaces(0, columns: 2, columnWidth: 100, cellHeight: 40, gap: 10).height, 0);
  });

  test('masonry: each in the column kept for it', () {
    final p = masonryPlaces([50, 80, 30, 60], columns: 2, columnWidth: 100, gap: 10, kept: [0, 1, 1, 0]);
    expect(p.offsets, const [Offset(0, 0), Offset(110, 0), Offset(110, 90), Offset(0, 60)]);
    expect(p.height, 120);
  });

  testWidgets('resized with as many columns, no child hops to another as heights change', (tester) async {
    // Children whose heights cross as the width does: placed anew, the third would change columns.
    Widget grid(double width) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: ReflowGrid(
            mode: ReflowMode.masonry,
            minColumnWidth: 100,
            gap: 10,
            children: [
              SizedBox(key: const ValueKey(0), height: width - 200),
              SizedBox(key: const ValueKey(1), height: 340 - width),
              const SizedBox(key: ValueKey(2), height: 20),
            ],
          ),
        ),
      ),
    );
    double left() => tester.getTopLeft(find.byKey(const ValueKey(2))).dx;
    await tester.pumpWidget(grid(210));
    expect(left(), 0);
    await tester.pumpWidget(grid(290));
    expect(left(), 0, reason: 'its column, though the other is shorter now');
    await tester.pumpWidget(grid(320));
    expect(left(), 220, reason: 'three columns: placed anew');
  });

  testWidgets('a narrower width: the children are at their places at once', (tester) async {
    await tester.pumpWidget(_grid(320, ReflowMode.masonry));
    expect(tester.getTopLeft(find.byKey(const ValueKey(2))), const Offset(220, 0));
    await tester.pumpWidget(_grid(210, ReflowMode.masonry));
    expect(tester.getTopLeft(find.byKey(const ValueKey(2))), const Offset(0, 60));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the grid: every cell as tall as the tallest child; a tap reaches a moved child', (
    tester,
  ) async {
    var tapped = -1;
    await tester.pumpWidget(_grid(210, ReflowMode.grid));
    expect({for (var i = 0; i < 4; i++) tester.getSize(find.byKey(ValueKey(i)))}, {const Size(100, 80)});
    expect(tester.getTopLeft(find.byKey(const ValueKey(3))), const Offset(110, 90));
    Widget tappable(double width) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: ReflowGrid(
            mode: ReflowMode.grid,
            minColumnWidth: 100,
            gap: 10,
            children: [
              for (var i = 0; i < 4; i++)
                GestureDetector(
                  key: ValueKey(i),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => tapped = i,
                  child: const SizedBox(height: 40),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(tappable(430)); // four columns: 3 on the first row
    await tester.pumpWidget(tappable(210)); // two: 3 on the second
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey(3))));
    expect(tapped, 3);
  });

  testWidgets('each child is its own semantics node and keeps its state when the order changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Widget grid(List<int> order) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: Semantics(
          container: true,
          label: 'Recent',
          child: SizedBox(
            width: 210,
            child: ReflowGrid(
              mode: ReflowMode.masonry,
              minColumnWidth: 100,
              gap: 10,
              children: [for (final i in order) _Kept(key: ValueKey(i), label: 'card $i')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(grid([0, 1, 2]));
    for (var i = 0; i < 3; i++) {
      final node = tester.getSemantics(find.byKey(ValueKey(i)));
      expect(node.label, 'card $i', reason: 'not merged into the grid\'s node');
      expect(node.rect.size, const Size(100, 40));
    }
    final kept = tester.state(find.byKey(const ValueKey(2)));
    await tester.pumpWidget(grid([2, 0, 1]));
    await tester.pumpAndSettle();
    expect(tester.state(find.byKey(const ValueKey(2))), same(kept), reason: 'moved, not rebuilt');
    expect(tester.getTopLeft(find.byKey(const ValueKey(2))), Offset.zero);
    semantics.dispose();
  });
}

/// A labelled box with a state of its own.
class _Kept extends StatefulWidget {
  const _Kept({super.key, required this.label});

  final String label;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  @override
  Widget build(BuildContext context) => Semantics(label: widget.label, child: const SizedBox(height: 40));
}
