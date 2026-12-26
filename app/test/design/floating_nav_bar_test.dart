// The screens' bar, a solid capsule (internal 1617): a tap picks, a slide along it picks on
// letting go. Minimizable, it rests as the selected item's circle: a tap opens it, a hold
// slides along it.

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const _icons = [FLucideIcons.house, FLucideIcons.circleCheckBig, FLucideIcons.calendar];

FloatingNavBar _bar(
  int selected,
  ValueChanged<int> onSelect, {
  double width = 70,
  bool minimizable = false,
}) => FloatingNavBar(
  key: const Key('bar'),
  items: [for (final (i, icon) in _icons.indexed) (key: Key('item-$i'), icon: icon, label: 'Item $i')],
  selected: selected,
  onSelect: onSelect,
  item: Size(width, 52.5),
  minimizable: minimizable,
);

final _circle = find.byKey(FloatingNavBar.circleKey);
Finder _item(int i) => find.byKey(Key('item-$i'));
final _capsule = find.byType(FloatingCapsule);

/// A bar at the screen's bottom left whose picks stick, on a page counting taps.
Future<List<int>> _pumpPlaced(WidgetTester tester, {List<int>? pageTaps, bool minimizable = true}) async {
  final picked = <int>[];
  var selected = 1;
  await _pump(
    tester,
    Stack(
      children: [
        Positioned.fill(child: GestureDetector(onTap: () => pageTaps?.add(1))),
        Positioned(
          left: 16,
          bottom: 20,
          child: StatefulBuilder(
            builder: (context, setState) => _bar(selected, (i) {
              picked.add(i);
              setState(() => selected = i);
            }, minimizable: minimizable),
          ),
        ),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return picked;
}

Future<void> _pump(WidgetTester tester, Widget bar) => tester.pumpWidget(
  ProviderScope(
    child: NoteDuoApp(home: Center(child: bar)),
  ),
);

/// Where item [i] sits on the open bar.
Offset _at(WidgetTester tester, int i) {
  final bar = tester.getRect(find.byKey(const Key('bar')));
  return Offset(bar.left + 4 + (i + 0.5) * (bar.width - 8) / 3, bar.center.dy);
}

void main() {
  testWidgets('a solid capsule at the bar\'s size, no package; a tap picks an item', (tester) async {
    final picked = <int>[];
    await _pump(tester, _bar(0, picked.add));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('bar'))), const Size(218, 60.5));
    expect(tester.getSize(_capsule), const Size(218, 60.5));
    expect(find.byType(BackdropFilter), findsNothing, reason: 'no blur anywhere (internal 1617)');
    expect(_circle, findsNothing, reason: 'not minimizable');

    await tester.tap(_item(2));
    await tester.pumpAndSettle();
    expect(picked, [2]);
    await tester.tap(_item(1));
    await tester.pumpAndSettle();
    expect(picked, [2, 1]);
  });

  testWidgets('a slide along the bar moves the selection under the finger and picks as it lets go', (
    tester,
  ) async {
    final picked = await _pumpPlaced(tester, minimizable: false);
    final selection = find.byKey(const Key('nav-bar-selected'));
    final slide = await tester.startGesture(_at(tester, 1));
    for (var step = 1; step <= 10; step++) {
      await slide.moveTo(Offset.lerp(_at(tester, 1), _at(tester, 2), step / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getCenter(selection).dx, moreOrLessEquals(_at(tester, 2).dx, epsilon: 2));
    expect(picked, isEmpty, reason: 'not before letting go');
    await slide.up();
    await tester.pumpAndSettle();
    expect(picked, [2]);
  });

  testWidgets('sized: narrower items, the bar with them', (tester) async {
    final bar = _bar(1, (_) {});
    expect(bar.itemWidthFor(100), FloatingNavBar.minItemWidth);
    expect(bar.itemWidthFor(150), (150 - 8) / 3);
    expect(bar.itemWidthFor(500), 70);
    await _pump(tester, bar.sized(50));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('bar'))), const Size(158, 60.5));
  });

  testWidgets(
    "minimizable: it rests as the selected item's circle; a tap springs it open, a pick closes it",
    (tester) async {
      final picked = await _pumpPlaced(tester);
      expect(_circle, findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(_item(i), findsNothing, reason: 'only the circle');
      }
      final bar = tester.getRect(find.byKey(const Key('bar')));
      expect(tester.getSize(_capsule), const Size(60.5, 60.5), reason: 'a circle as tall as the bar');
      expect(tester.getCenter(_circle).dx, moreOrLessEquals(bar.left + bar.height / 2, epsilon: 1));

      await tester.tap(_circle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getSize(_capsule).width, inExclusiveRange(60.5, 218), reason: 'on its way open');
      await tester.pumpAndSettle();
      expect(tester.getSize(_capsule), const Size(218, 60.5));
      expect(_circle, findsNothing);
      await tester.tap(_item(2));
      await tester.pumpAndSettle();
      expect(picked, [2]);
      expect(_circle, findsOneWidget, reason: 'closed after the pick');
      expect(tester.getSize(_capsule), const Size(60.5, 60.5));

      // A tap on the picked item closes it too, telling nothing.
      await tester.tap(_circle);
      await tester.pumpAndSettle();
      await tester.tap(_item(2));
      await tester.pump(FloatingNavBar.closeDelay); // Nothing moves meanwhile: settling won't wait.
      await tester.pumpAndSettle();
      expect(_circle, findsOneWidget);
      expect(picked, [2]);
    },
  );

  testWidgets('a tap elsewhere closes it, picking nothing; beside the circle, taps reach the page', (
    tester,
  ) async {
    final taps = <int>[];
    final picked = await _pumpPlaced(tester, pageTaps: taps);
    final bar = tester.getRect(find.byKey(const Key('bar')));
    await tester.tapAt(Offset(bar.right - 20, bar.center.dy));
    await tester.pumpAndSettle();
    expect(taps, [1], reason: 'the bar is only its circle');

    await tester.tap(_circle);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    expect(_circle, findsOneWidget);
    expect(picked, isEmpty);
    expect(taps, [1, 1], reason: 'the tap that closes it goes to the page too');
  });

  testWidgets('a hold opens it under the finger; sliding along it picks the item let go on', (tester) async {
    final picked = await _pumpPlaced(tester);
    final hold = await tester.startGesture(tester.getCenter(_circle));
    await tester.pump(FloatingNavBar.holdDelay + const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_item(0), findsOneWidget, reason: 'open under the finger');
    final (from, to) = (_at(tester, 0), _at(tester, 2));
    for (var step = 1; step <= 10; step++) {
      await hold.moveTo(Offset.lerp(from, to, step / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(picked, isEmpty, reason: 'not before letting go');
    await hold.up();
    await tester.pump(FloatingNavBar.closeDelay); // Already on the pick: nothing moves meanwhile.
    await tester.pumpAndSettle();
    expect(picked, [2]);
    expect(_circle, findsOneWidget, reason: 'closed after the pick');

    // Held and let go where it began: open, nothing picked.
    final still = await tester.startGesture(tester.getCenter(_circle));
    await tester.pump(FloatingNavBar.holdDelay + const Duration(milliseconds: 50));
    await still.up();
    await tester.pumpAndSettle();
    expect(_item(1), findsOneWidget);
    expect(picked, [2]);
  });
}
