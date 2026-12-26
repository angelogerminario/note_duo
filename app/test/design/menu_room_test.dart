// A menu's room: it keeps above the keyboard and the bar riding on it (the note's toolbar,
// drawn in the root layer, painted over menus in the Navigator's), takes its side again when
// the keyboard comes up under it, isn't boxed in a pane's own Navigator nor blind to the
// keyboard in a window; and small arrows say there is more above or below in a menu that
// scrolls.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const _phone = Size(400, 860);
const _keyboard = 336.0;
const _keyboardTop = 860.0 - _keyboard;
const _menuKey = Key('menu');

final _log = <String>[];

List<FItemGroupMixin> _items(int count) => [
  FItemGroup(
    children: [
      for (var i = 0; i < count; i++)
        MenuAction(key: Key('item-$i'), title: 'Item $i', onPress: () => _log.add('Item $i')),
    ],
  ),
];

/// A phone-sized app around [home]; Mac-sized on the Mac.
Future<void> _pump(WidgetTester tester, Widget home, {TargetPlatform platform = TargetPlatform.iOS}) async {
  _log.clear();
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.physicalSize = _phone * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(child: NoteDuoApp(home: home)));
  await tester.pumpAndSettle();
}

/// A box that opens a context menu of [count] items where it is tapped.
Widget _contextBox(int count) => Builder(
  builder: (context) => GestureDetector(
    key: const Key('page'),
    behavior: HitTestBehavior.opaque,
    onTapUp: (d) => showMenuOverlay(
      context: context,
      key: _menuKey,
      menu: _items(count),
      position: d.globalPosition & Size.zero,
    ),
    child: const SizedBox.expand(),
  ),
);

void _keyboardUp(WidgetTester tester, [double height = _keyboard]) =>
    tester.view.viewInsets = FakeViewPadding(bottom: height * tester.view.devicePixelRatio);

/// The open menu's surface (its list and arrows).
Rect _menu(WidgetTester tester) => tester.getRect(find.byType(MenuScroll));

bool _arrow(WidgetTester tester, String which) => !tester
    .widget<IgnorePointer>(
      find.descendant(of: find.byKey(Key('menu-more-$which')), matching: find.byType(IgnorePointer)).first,
    )
    .ignoring;

void main() {
  testWidgets('a context menu by the keyboard opens above it, all of it in view', (tester) async {
    await _pump(tester, _contextBox(8));
    _keyboardUp(tester);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, _keyboardTop - 30));
    await tester.pumpAndSettle();
    final menu = _menu(tester);
    expect(menu.bottom, lessThanOrEqualTo(_keyboardTop - 30), reason: 'above its point: $menu');
    for (var i = 0; i < 8; i++) {
      final item = tester.getRect(find.byKey(Key('item-$i')));
      expect(item.bottom, lessThanOrEqualTo(_keyboardTop), reason: 'Item $i over the keyboard');
    }
    expect(_arrow(tester, 'below') || _arrow(tester, 'above'), isFalse, reason: 'it all fits: no arrows');
    await tester.tap(find.text('Item 7'));
    await tester.pumpAndSettle();
    expect(_log, ['Item 7']);
  });

  testWidgets('the keyboard coming up under an open menu takes it above its point', (tester) async {
    await _pump(tester, _contextBox(8));
    const point = Offset(200, _keyboardTop - 40);
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(_menu(tester).top, greaterThanOrEqualTo(point.dy), reason: 'below its point: it fits');
    _keyboardUp(tester);
    await tester.pumpAndSettle();
    final menu = _menu(tester);
    expect(menu.bottom, lessThanOrEqualTo(point.dy), reason: 'above it now: $menu');
    expect(menu.top, greaterThanOrEqualTo(0));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(_menu(tester).top, greaterThanOrEqualTo(point.dy), reason: 'below again with the keyboard gone');
  });

  testWidgets('it keeps above a bar on the keyboard (the note’s toolbar), not one it opens from', (
    tester,
  ) async {
    const bar = Rect.fromLTWH(20, _keyboardTop - 12 - 48, 360, 48);
    await _pump(
      tester,
      Stack(
        children: [
          Positioned.fill(child: _contextBox(6)),
          Positioned.fromRect(
            rect: bar,
            child: Builder(
              builder: (context) => GestureDetector(
                key: const Key('bar-button'),
                behavior: HitTestBehavior.opaque,
                onTap: () => showMenuOverlay(context: context, key: _menuKey, menu: _items(3)),
              ),
            ),
          ),
        ],
      ),
    );
    final bars = FloatingBars.of(tester.element(find.byKey(const Key('page'))))!;
    _keyboardUp(tester);
    bars.put(#toolbar, bar);
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(200, _keyboardTop - 90));
    await tester.pumpAndSettle();
    expect(_menu(tester).bottom, lessThanOrEqualTo(bar.top), reason: 'over the bar, not under it');
    await tester.tapAt(const Offset(200, 40)); // closes it
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('bar-button')));
    await tester.pumpAndSettle();
    expect(
      _menu(tester).bottom,
      moreOrLessEquals(bar.top - menuGap, epsilon: 6),
      reason: 'by its button, as from any button',
    );
  });

  testWidgets('it opens over what the root layer holds (the toolbar’s portal), and takes its taps', (
    tester,
  ) async {
    final portal = OverlayPortalController()..show();
    await _pump(
      tester,
      OverlayPortal(
        controller: portal,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: (_) => Positioned(
          left: 0,
          right: 0,
          top: 300,
          height: 300,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _log.add('bar'),
            child: const SizedBox.expand(),
          ),
        ),
        child: _contextBox(6),
      ),
    );
    await tester.tapAt(const Offset(100, 250)); // the page above the "bar": a menu down over it
    await tester.pumpAndSettle();
    final item = tester.getCenter(find.byKey(const Key('item-3')));
    expect(item.dy, greaterThan(300), reason: 'over the bar');
    await tester.tapAt(item);
    await tester.pumpAndSettle();
    expect(_log, ['Item 3']);
  });

  testWidgets('from a pane’s own Navigator in a window: not boxed in it, and the keyboard counts', (
    tester,
  ) async {
    await _pump(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: 300,
          // A window's inside: no insets (FloatingWindow), a Navigator of its own (Settings).
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.zero),
              child: Navigator(
                onGenerateRoute: (_) => PageRouteBuilder<void>(
                  pageBuilder: (context, _, _) => Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Builder(
                        builder: (context) => GestureDetector(
                          key: const Key('open'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => showMenuOverlay(context: context, key: _menuKey, menu: _items(30)),
                          child: const SizedBox(width: 80, height: 30),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _keyboardUp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    final menu = _menu(tester);
    expect(menu.bottom, greaterThan(300), reason: 'past the pane: $menu');
    expect(menu.bottom, lessThanOrEqualTo(_keyboardTop), reason: 'over the keyboard');
    expect(find.ancestor(of: find.byKey(_menuKey), matching: find.byType(Navigator)), findsNothing);
  });

  testWidgets('a menu about the caret’s line goes above or below it, never over it', (tester) async {
    Rect? line;
    await _pump(
      tester,
      Builder(
        builder: (context) => GestureDetector(
          key: const Key('page'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => showContextMenuBy(context, line = d.globalPosition & const Size(2, 24), _items(8)),
          child: const SizedBox.expand(),
        ),
      ),
    );
    _keyboardUp(tester);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, _keyboardTop - 60));
    await tester.pumpAndSettle();
    expect(_menu(tester).bottom, lessThanOrEqualTo(line!.top), reason: 'above it by the keyboard');
    await tester.tapAt(const Offset(390, 20));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 120));
    await tester.pumpAndSettle();
    expect(_menu(tester).top, greaterThanOrEqualTo(line!.bottom), reason: 'below it with room there');
  });

  testWidgets('arrows say there is more below or above; a tap on one scrolls that way', (tester) async {
    await _pump(tester, _contextBox(40));
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    expect((_arrow(tester, 'above'), _arrow(tester, 'below')), (false, true));
    final first = tester.getRect(find.byKey(const Key('item-0'))).top;

    await tester.tap(find.byKey(const Key('menu-more-below')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const Key('item-0'))).top, lessThan(first - 100), reason: 'a page down');
    expect((_arrow(tester, 'above'), _arrow(tester, 'below')), (true, true));
    expect(_log, isEmpty, reason: 'the arrow takes the tap, not the item under it');

    await tester.ensureVisible(find.byKey(const Key('item-39')));
    await tester.pumpAndSettle();
    expect((_arrow(tester, 'above'), _arrow(tester, 'below')), (true, false));
    await tester.tap(find.byKey(const Key('menu-more-above')));
    await tester.pumpAndSettle();
    expect(_arrow(tester, 'below'), isTrue);
  });

  testWidgets('on the Mac the keys bring an item scrolled off into view, clear of the arrows', (
    tester,
  ) async {
    await _pump(tester, _contextBox(40), platform: TargetPlatform.macOS);
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    final menu = _menu(tester);
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final item = tester.getRect(find.byKey(const Key('item-24')));
    expect(item.bottom, lessThanOrEqualTo(menu.bottom - MenuScroll.band + 1), reason: '$item in $menu');
    expect(item.top, greaterThanOrEqualTo(menu.top + MenuScroll.band - 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_log, ['Item 24']);
  });
}
