// A row that drags and has a menu (DragWithMenu: a file in the sidebar, a to-do in the calendar;
// internal 1164): a touch holds, then drags; a hold that doesn't move shows the menu when the
// finger lifts; a mouse drags at once and right-clicks for the menu.
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const _row = Key('row'), _target = Key('target');

/// The row over a drop target; what was dropped goes in [dropped].
/// [made]: the menu is made as it opens, and counted there.
Future<void> _pump(WidgetTester tester, List<String> dropped, {List<String>? made}) async {
  final menu = [
    FItemGroup(
      children: [MenuAction(title: 'Rename', onPress: () {})],
    ),
  ];
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: Column(
          children: [
            DragWithMenu<String>(
              data: 'Plan',
              feedback: const SizedBox(width: 40, height: 20),
              menu: made == null ? menu : const [],
              menuOf: made == null
                  ? null
                  : () {
                      made.add('menu');
                      return menu;
                    },
              child: const SizedBox(key: _row, width: 200, height: 44, child: Text('Plan')),
            ),
            const SizedBox(height: 100),
            DragTarget<String>(
              onAcceptWithDetails: (d) => dropped.add(d.data),
              builder: (_, _, _) => const SizedBox(key: _target, width: 200, height: 80),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _drag(WidgetTester tester, {Duration hold = Duration.zero, PointerDeviceKind? kind}) async {
  final from = tester.getCenter(find.byKey(_row)), to = tester.getCenter(find.byKey(_target));
  final gesture = await tester.startGesture(from, kind: kind ?? PointerDeviceKind.touch);
  await tester.pump(hold);
  await gesture.moveTo(Offset.lerp(from, to, 0.5)!);
  await tester.pump();
  await gesture.moveTo(to);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a touch: a hold that moves drags; one that stays shows the menu', (tester) async {
    final dropped = <String>[];
    await _pump(tester, dropped);
    await _drag(tester);
    expect(dropped, isEmpty, reason: 'without a hold a touch scrolls, not drags');
    await _drag(tester, hold: const Duration(milliseconds: 600));
    expect(dropped, ['Plan']);
    expect(find.text('Rename'), findsNothing);

    final gesture = await tester.startGesture(tester.getCenter(find.byKey(_row)));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
  });

  testWidgets('a mouse drags at once; a right click shows the menu', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final dropped = <String>[];
    await _pump(tester, dropped);
    await _drag(tester, kind: PointerDeviceKind.mouse);
    expect(dropped, ['Plan']);
    await tester.tap(find.byKey(_row), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a menu given to be made is made as it opens, once each time', (tester) async {
    final made = <String>[];
    await _pump(tester, [], made: made);
    expect(made, isEmpty);
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(_row)));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    expect(made, hasLength(1));
  });
}
