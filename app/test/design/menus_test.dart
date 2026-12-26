// A popover menu longer than the window (a folder's notes from the path, internal 336) stays in
// the window and scrolls inside, below its button or above it, whichever side has more room.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const window = Size(1100, 800);

/// A button at [alignment] in a Mac-sized window opening a menu of 60 notes; [picked] gets the
/// note pressed.
Future<void> pumpButton(WidgetTester tester, Alignment alignment, void Function(int) picked) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.physicalSize = window * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: Align(
          alignment: alignment,
          child: Builder(
            builder: (context) => GestureDetector(
              key: const Key('open'),
              behavior: HitTestBehavior.opaque,
              onTap: () => showMenuOverlay(
                context: context,
                key: const Key('long-menu'),
                menu: [
                  FItemGroup(
                    children: [
                      for (var i = 0; i < 60; i++)
                        MenuAction(key: Key('note-$i'), title: 'Note $i', onPress: () => picked(i)),
                    ],
                  ),
                ],
              ),
              child: const SizedBox(width: 80, height: 30),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect menuRect(WidgetTester tester) => tester.getRect(
  find.descendant(of: find.byKey(const Key('long-menu')), matching: find.byType(FItemGroup)).first,
);

void main() {
  for (final (place, alignment, below) in [
    ('top', Alignment.topCenter, true),
    ('bottom', Alignment.bottomCenter, false),
  ]) {
    testWidgets('a menu longer than the window from a button at the $place stays in it and scrolls', (
      tester,
    ) async {
      int? picked;
      await pumpButton(tester, alignment, (i) => picked = i);
      final button = tester.getRect(find.byKey(const Key('open')));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      final menu = menuRect(tester);
      expect(menu.top, greaterThanOrEqualTo(0));
      expect(menu.bottom, lessThanOrEqualTo(window.height));
      expect(below ? menu.top >= button.bottom : menu.bottom <= button.top, isTrue, reason: '$menu');
      expect(find.byKey(const Key('note-59')).hitTestable(), findsNothing, reason: 'the end is scrolled off');

      await tester.ensureVisible(find.byKey(const Key('note-59')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note-59')));
      await tester.pumpAndSettle();
      expect(picked, 59);
      expect(find.byKey(const Key('long-menu')), findsNothing);
    });
  }
}
