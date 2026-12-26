// The app's one menu: it opens by its button and takes taps at once; its button tapped again closes it (the
// tap doesn't reach the button and open it again, the bug of forui's popovers); a tap outside closes it
// without reaching what's under it; on the Mac the keys move in it and Esc closes it, giving the focus back;
// on a phone it leaves the focus (a field's keyboard) where it is.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const _window = Size(1100, 800);

/// What was pressed: the button (each opening), the box under the menu, the menu's items.
final _log = <String>[];
final _field = FocusNode(debugLabel: 'field');

Future<void> _pump(WidgetTester tester, TargetPlatform platform) async {
  _log.clear();
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.physicalSize = _window * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: Stack(
          children: [
            Positioned(
              left: 100,
              top: 100,
              child: Builder(
                builder: (context) => GestureDetector(
                  key: const Key('open'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _log.add('open');
                    showMenuOverlay(context: context, key: const Key('menu'), menu: _menu);
                  },
                  child: const SizedBox(width: 80, height: 30),
                ),
              ),
            ),
            Positioned(
              left: 600,
              top: 500,
              child: GestureDetector(
                key: const Key('under'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _log.add('under'),
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
            Positioned(
              left: 600,
              top: 100,
              child: Focus(focusNode: _field, child: const SizedBox(width: 10, height: 10)),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _menu = [
  FItemGroup(
    children: [
      MenuAction(title: 'One', onPress: () => _log.add('One')),
      MenuAction(title: 'Two', onPress: () => _log.add('Two')),
      MenuSubmenu(
        title: 'More',
        submenu: [
          FItemGroup(
            children: [MenuAction(title: 'Three', onPress: () => _log.add('Three'))],
          ),
        ],
      ),
    ],
  ),
];

bool _shown() => find.byType(MenuEntry).evaluate().isNotEmpty;

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('it opens below its button and takes taps at once', (tester) async {
    await _pump(tester, TargetPlatform.iOS);
    await tester.tap(find.byKey(const Key('open')));
    await tester.pump(); // measured
    await tester.pump(); // placed
    expect(find.text('One').hitTestable(), findsOneWidget);
    await tester.pumpAndSettle();
    final button = tester.getRect(find.byKey(const Key('open')));
    final menu = tester.getRect(find.byType(ToolbarPill));
    expect(menu.top, moreOrLessEquals(button.bottom + menuGap));
    expect(menu.center.dx, moreOrLessEquals(button.center.dx));
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    expect(_log, ['open', 'One']);
    expect(_shown(), isFalse);
  });

  testWidgets('its button tapped again closes it, and doesn’t open it again', (tester) async {
    await _pump(tester, TargetPlatform.iOS);
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(_shown(), isTrue);
    await tester.tap(find.byKey(const Key('open')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_shown(), isFalse);
    expect(_log, ['open'], reason: 'the closing tap stayed on the barrier');
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(_shown(), isTrue);
  });

  testWidgets('a tap outside closes it without reaching what’s under it', (tester) async {
    await _pump(tester, TargetPlatform.macOS);
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('under')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_shown(), isFalse);
    expect(_log, ['open']);
    await tester.tap(find.byKey(const Key('under')));
    expect(_log, ['open', 'under']);
  });

  testWidgets('on the Mac the keys move in it, open its submenu and close it', (tester) async {
    await _pump(tester, TargetPlatform.macOS);
    _field.requestFocus();
    await tester.pump();
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(_field.hasFocus, isFalse, reason: 'the menu has the keys');
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.arrowDown); // More
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    await _key(tester, LogicalKeyboardKey.escape); // back
    expect(find.text('One'), findsOneWidget);
    expect(_shown(), isTrue);
    await _key(tester, LogicalKeyboardKey.arrowUp);
    await _key(tester, LogicalKeyboardKey.home); // One
    await _key(tester, LogicalKeyboardKey.arrowDown); // Two
    await _key(tester, LogicalKeyboardKey.enter);
    expect(_log, ['open', 'Two']);
    expect(_shown(), isFalse);
    expect(_field.hasFocus, isTrue, reason: 'the focus went back');

    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    await _key(tester, LogicalKeyboardKey.escape);
    expect(_shown(), isFalse);
    expect(_field.hasFocus, isTrue);
  });

  testWidgets('on a phone it leaves the focus where it is (a field keeps its keyboard)', (tester) async {
    await _pump(tester, TargetPlatform.iOS);
    _field.requestFocus();
    await tester.pump();
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(_field.hasFocus, isTrue);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(_log, ['open', 'Three']);
    expect(_field.hasFocus, isTrue);
  });

  group('placeMenu', () {
    const bounds = Rect.fromLTRB(12, 12, 388, 788);
    const size = Size(200, 300);

    test('below its button when it fits, centred on it', () {
      const button = Rect.fromLTWH(100, 100, 40, 30);
      final place = placeMenu(button, size, bounds, atPoint: false);
      expect(place.above, isFalse);
      final rect = menuRect(button, size, bounds, atPoint: false, above: false, leftward: false);
      expect(rect.left, 20, reason: 'centred, then kept inside the window');
      expect(place.origin.y, -1);
      expect(
        rect.left + (place.origin.x + 1) / 2 * rect.width,
        moreOrLessEquals(120),
        reason: 'blooms from it',
      );
    });

    test('above its button when it doesn’t fit below and there is more room above', () {
      const button = Rect.fromLTWH(100, 600, 40, 30);
      final place = placeMenu(button, size, bounds, atPoint: false);
      expect(place.above, isTrue);
      expect(place.origin.y, 1);
      expect(placeMenu(button, const Size(200, 100), bounds, atPoint: false).above, isFalse);
    });

    test('a context menu: right of its point, left of it near the right edge', () {
      final right = placeMenu(
        Rect.fromCenter(center: const Offset(50, 50), width: 0, height: 0),
        size,
        bounds,
        atPoint: true,
      );
      expect((right.leftward, right.origin), (false, Alignment.topLeft));
      final left = placeMenu(
        Rect.fromCenter(center: const Offset(350, 50), width: 0, height: 0),
        size,
        bounds,
        atPoint: true,
      );
      expect((left.leftward, left.origin), (true, Alignment.topRight));
    });
  });
}
