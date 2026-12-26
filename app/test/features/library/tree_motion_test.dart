import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/library/tree_motion.dart';
import 'package:note_duo/features/library/tree_shown.dart';

import '../../design/morph_finders.dart';

// The sidebar tree's rows make room and bloom in, one after the other, when a folder opens,
// and fade and shrink away when it closes (the toolbar's morph, internal 434).

const _rowHeight = 30.0;

Widget _list(
  List<String> rows, {
  bool animate = true,
  bool reduceMotion = false,
  VoidCallback? onMade,
  ScrollController? controller,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: CustomScrollView(
      controller: controller,
      slivers: [
        AnimatedTreeRows<String>(
          rows: rows,
          extent: _rowHeight,
          keyOf: (row) => row,
          animate: animate,
          itemBuilder: (row) {
            onMade?.call();
            return SizedBox(height: _rowHeight, child: Text(row));
          },
        ),
      ],
    ),
  ),
);

/// The rows that are growing or shrinking.
final _moving = find.byWidgetPredicate((w) => w is MorphEntrance && w.animation != kAlwaysCompleteAnimation);

/// The room the list gives a row.
double _height(WidgetTester tester, String row) =>
    tester.getSize(find.ancestor(of: find.text(row), matching: find.byType(ClipRect)).last).height;

/// A row's look: how opaque, how big and whether it is blurred.
({double opacity, double scale, bool blurred}) _look(WidgetTester tester, String row) {
  final look = morphLookAround(tester, find.text(row));
  return (opacity: look.opacity, scale: look.scale, blurred: look.sigma > 0);
}

void main() {
  testWidgets('opened: the new rows grow from nothing to their height, in place', (tester) async {
    await tester.pumpWidget(_list(['a', 'b']));
    expect(_moving, findsNothing);

    await tester.pumpWidget(_list(['a', 'a/1', 'a/2', 'b']));
    expect(_moving, findsNWidgets(2));
    expect(_height(tester, 'a/1'), 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_height(tester, 'a/1'), inExclusiveRange(0, _rowHeight));
    expect(tester.getTopLeft(find.text('a/2')).dy, lessThan(tester.getTopLeft(find.text('b')).dy));

    await tester.pumpAndSettle();
    expect(_moving, findsNothing);
    expect(tester.getTopLeft(find.text('b')).dy, _rowHeight * 3);
  });

  testWidgets('closed: the rows shrink where they were, then leave the list', (tester) async {
    await tester.pumpWidget(_list(['a', 'a/1', 'a/2', 'b']));
    await tester.pumpWidget(_list(['a', 'b']));

    // Still there, between their folder and the next row, until they have shrunk.
    expect(find.text('a/1'), findsOneWidget);
    expect(tester.getTopLeft(find.text('a/2')).dy, lessThan(tester.getTopLeft(find.text('b')).dy));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_height(tester, 'a/2'), inExclusiveRange(0, _rowHeight));

    await tester.pumpAndSettle();
    expect(find.text('a/1'), findsNothing);
    expect(find.text('a/2'), findsNothing);
    expect(tester.getTopLeft(find.text('b')).dy, _rowHeight);
  });

  testWidgets('opened: each row comes out of a blur, springing up, a little after the one above', (
    tester,
  ) async {
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.pumpWidget(_list(['a', 'a/1', 'a/2', 'a/3', 'b']));
    final first = _look(tester, 'a/1');
    expect(first.opacity, 0);
    expect(first.scale, lessThan(1));
    expect(first.blurred, isTrue);

    await tester.pump(const Duration(milliseconds: 90));
    final (one, two, three) = (_look(tester, 'a/1'), _look(tester, 'a/2'), _look(tester, 'a/3'));
    expect(one.opacity, greaterThan(two.opacity));
    expect(two.opacity, greaterThan(three.opacity));
    expect(three.opacity, lessThan(1));
    expect(_look(tester, 'a'), (opacity: 1.0, scale: 1.0, blurred: false)); // the folder stays still

    // The spring takes a row past its full size before it settles.
    var biggest = 0.0;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      biggest = math.max(biggest, _look(tester, 'a/1').scale);
    }
    expect(biggest, greaterThan(1));

    await tester.pumpAndSettle();
    for (final row in ['a/1', 'a/2', 'a/3']) {
      expect(_look(tester, row), (opacity: 1.0, scale: 1.0, blurred: false));
    }
  });

  testWidgets('closed: the rows blur and shrink first, then give their room back', (tester) async {
    await tester.pumpWidget(_list(['a', 'a/1', 'b']));
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.pump(const Duration(milliseconds: 50));
    final going = _look(tester, 'a/1');
    expect(going.opacity, inExclusiveRange(0, 1));
    expect(going.scale, lessThan(1));
    expect(going.blurred, isTrue);
    expect(_height(tester, 'a/1'), _rowHeight); // its room still there
  });

  testWidgets('reopened while closing: the rows come back as new ones', (tester) async {
    await tester.pumpWidget(_list(['a', 'a/1', 'b']));
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_list(['a', 'a/1', 'b']));

    expect(find.text('a/1'), findsOneWidget); // one row, not the leaving one and a new one
    await tester.pumpAndSettle();
    expect(find.text('a/1'), findsOneWidget);
    expect(_moving, findsNothing);
    expect(tester.getTopLeft(find.text('b')).dy, _rowHeight * 2);
  });

  testWidgets('a filter (animate off) and Reduce Motion change the rows at once', (tester) async {
    await tester.pumpWidget(_list(['a', 'b']));
    await tester.pumpWidget(_list(['a', 'a/1', 'b'], animate: false));
    expect(_moving, findsNothing);
    // The build that turns it back on doesn't move either.
    await tester.pumpWidget(_list(['a', 'b']));
    expect(find.text('a/1'), findsNothing);

    await tester.pumpWidget(_list(['a', 'a/1', 'b'], reduceMotion: true));
    expect(_moving, findsNothing);
    expect(find.text('a/1'), findsOneWidget);
  });

  testWidgets('rows keep their state: one that moved up, one that grew in', (tester) async {
    await tester.pumpWidget(_list(['a', 'b', 'c']));
    final c = tester.element(find.text('c'));
    await tester.pumpWidget(_list(['a', 'a/1', 'c']));
    final grown = tester.element(find.text('a/1'));
    expect(tester.element(find.text('c')), same(c));
    await tester.pumpAndSettle();
    expect(tester.element(find.text('c')), same(c));
    expect(tester.element(find.text('a/1')), same(grown));
  });

  group('a big folder', () {
    final big = [for (var i = 0; i < 1000; i++) 'a/$i'];
    late int made;
    setUp(() => made = 0);
    Widget list(List<String> rows, {double offset = 0}) => _list(
      rows,
      onMade: () => made++,
      controller: ScrollController(initialScrollOffset: offset),
    );

    // 600 high: 20 rows in view, and Flutter keeps 250 more ready under them.
    testWidgets('opens and closes making only the rows seen', (tester) async {
      await tester.pumpWidget(list(['a', 'b']));
      made = 0;
      await tester.pumpWidget(list(['a', ...big, 'b']));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('a/0'), findsOneWidget);
      expect(find.text('b'), findsNothing, reason: 'pushed out of view at once');
      await tester.pumpAndSettle();
      expect(made, lessThan(90));
      expect(find.text('a/18'), findsOneWidget);

      made = 0;
      await tester.pumpWidget(list(['a', 'b']));
      await tester.pumpAndSettle();
      expect(made, lessThan(90));
      expect(tester.getTopLeft(find.text('b')).dy, _rowHeight);
    });

    testWidgets('scrolled into: what is under it follows as it closes', (tester) async {
      final under = [for (var i = 0; i < 50; i++) 'u$i'];
      await tester.pumpWidget(list(['a', ...big, ...under], offset: 15000));
      await tester.pumpWidget(list(['a', ...under], offset: 15000));
      await tester.pumpAndSettle();
      expect(find.text('u49'), findsOneWidget, reason: 'scrolled back to the end of the shorter list');
      expect(find.text('a/500'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closed while it opens, and opened again: the rows end right', (tester) async {
      await tester.pumpWidget(list(['a', 'b']));
      await tester.pumpWidget(list(['a', ...big, 'b']));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(list(['a', 'b']));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(list(['a', ...big, 'b']));
      await tester.pumpAndSettle();
      for (var i = 0; i < 19; i++) {
        expect(tester.getTopLeft(find.text('a/$i')).dy, _rowHeight * (i + 1));
      }
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -40000));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('b')).dy, 600);
    });
  });

  test('rows out of view while they move are gathered in one, those seen stay', () {
    List<ShownRow<int>> rows(RowMotion motion, {required bool leaving}) => [
      ShownRow(-1),
      for (var i = 0; i < 100; i++) ShownRow(i, motion: motion, leaving: leaving, order: i),
      ShownRow(100),
    ];
    final motion = RowMotion(const TestVSync(), const Duration(seconds: 1));
    addTearDown(motion.dispose);
    for (final leaving in [false, true]) {
      final all = rows(motion, leaving: leaving);
      final few = gatherUnseen(all, extent: 10, top: 0, bottom: 100);
      expect(few.length, inInclusiveRange(12, 25));
      expect(few.where((s) => s.gathered.isNotEmpty), hasLength(1));
      expect(ungathered(few), all, reason: 'none lost, in order');
      for (final at in [0.0, 0.3, 0.7, 1.0]) {
        motion.controller.value = at;
        double tall(List<ShownRow<int>> rows) => rows.fold(0, (sum, s) => sum + s.tall(10));
        expect(tall(few), moreOrLessEquals(tall(all)), reason: 'the same room at each moment');
      }
      motion.controller.value = 0;
    }
  });
}
