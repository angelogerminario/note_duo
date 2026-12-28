// The desktop's title bar in the workspace (internal DESIGN §9, Window chrome): on the Mac the
// sidebar reaches the window's top and its vault button moves below the traffic lights, the
// tabs make room for them once the sidebar is folded away; on Windows the sidebar keeps the
// top and `+` moves left of the window's buttons. A narrow window has a phone's screens, their tops clear
// of the buttons too. The runner is a fake.
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/shell/workspace_screen.dart';

import 'support.dart';

Future<FakeWindowChrome> _pump(
  WidgetTester tester,
  TargetPlatform platform, {
  double? end = 71,
  Size size = const Size(1200, 800),
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  // The Mac's menu bar (PlatformMenuBar) talks to a menu channel the tests don't have.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, (_) async => null);
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.menu, null),
  );
  final chrome = FakeWindowChrome(end: end);
  await pumpNoteDuo(tester, await hostWith({'Note.md': '# Note\n'}), alphaOpen(), size: size, chrome: chrome);
  await tester.pumpAndSettle();
  return chrome;
}

({double height, double centerY}) _band(WidgetTester tester) =>
    WindowCaption.bandOf(tester.element(find.byType(WorkspaceScreen)));

ShellNotifier _shell(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen))).read(shellProvider.notifier);

double _width(WidgetTester tester, String key) => tester.getSize(find.byKey(Key(key))).width;

/// A double click at [at] with a mouse (clicks 150 ms apart).
Future<void> _doubleClick(WidgetTester tester, Offset at) async {
  for (final time in const [Duration(seconds: 2), Duration(seconds: 2, milliseconds: 150)]) {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.down(at, timeStamp: time);
    await mouse.up(timeStamp: time + const Duration(milliseconds: 40));
    await mouse.removePointer();
    await tester.pump();
  }
}

void main() {
  testWidgets('the Mac: the vault button below the traffic lights; room for them once the sidebar folds', (
    tester,
  ) async {
    final chrome = await _pump(tester, TargetPlatform.macOS);
    final band = _band(tester);
    expect(tester.getTopLeft(find.byKey(const Key('open-vaults'))).dy, greaterThanOrEqualTo(band.height));
    // Right under them, level with the page's bar.
    final row = tester.getRect(find.byKey(const Key('open-vaults')));
    expect(row.top - band.height, lessThan(8));
    // The page reaches the window's top: the tab row is the band.
    final strip = find.byKey(const Key('tab-strip'));
    expect(tester.getTopLeft(strip).dy, lessThan(band.centerY));
    expect(_width(tester, 'tab-room-leading'), 0);

    // The band moves and zooms the window: the sidebar's top, and the strip's empty end.
    await _doubleClick(tester, const Offset(150, 10));
    final empty = Offset(tester.getTopRight(find.byKey(const Key('tab-new'))).dx + 40, band.centerY);
    await _doubleClick(tester, empty);
    await tester.dragFrom(empty, const Offset(60, 40), kind: PointerDeviceKind.mouse);
    expect(chrome.calls, ['doubleClick', 'doubleClick', 'drag']);
    // A tab takes its own drag (to sort): the window stays.
    final tab = find.byKey(ValueKey('tab-title-${workspaceOf(tester).tabs.first.id}'));
    await tester.dragFrom(tester.getCenter(tab), const Offset(80, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(chrome.calls, hasLength(3));

    _shell(tester).setSidebarShown(false);
    await tester.pumpAndSettle();
    expect(_width(tester, 'tab-room-leading'), greaterThan(0));
    expect(tester.getTopLeft(tab).dx, greaterThan(71));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Windows: the sidebar keeps the top; + moves left of the window\'s buttons', (tester) async {
    await _pump(tester, TargetPlatform.windows, end: null);
    final band = _band(tester);
    expect(tester.getTopLeft(find.byKey(const Key('open-vaults'))).dy, lessThan(band.height));
    final buttons = find.byKey(const Key('window-buttons'));
    expect(tester.getTopRight(buttons), const Offset(1200, 0));
    final width = CaptionButtons.widthOf(tester.element(buttons));
    expect(tester.getTopRight(find.byKey(const Key('tab-new'))).dx, lessThanOrEqualTo(1200 - width));
    expect(_width(tester, 'tab-room-trailing'), greaterThan(0));

    // With the inspector open, the buttons sit over it: its content moves down, + doesn't.
    _shell(tester).setInspectorShown(true);
    await tester.pumpAndSettle();
    expect(_width(tester, 'tab-room-trailing'), 0);
    await tester.pump(const Duration(seconds: 1));
  });

  for (final (platform, end) in const [(TargetPlatform.macOS, 71.0), (TargetPlatform.windows, null)]) {
    testWidgets('a narrow window on ${platform.name}: every screen keeps clear of the window\'s buttons', (
      tester,
    ) async {
      const width = 480.0;
      await _pump(tester, platform, end: end, size: const Size(width, 800));
      final buttons = find.byKey(const Key('window-buttons'));
      final taken = end != null
          ? Rect.fromLTWH(0, 0, end, _band(tester).height)
          : tester.getRect(buttons.first);
      void clear(String screen) {
        for (final type in [FButton, FTappable, Icon, Text]) {
          for (final element in find.byType(type).hitTestable().evaluate()) {
            final own = find.ancestor(of: find.byWidget(element.widget), matching: buttons);
            if (own.evaluate().isNotEmpty) continue;
            final box = element.renderObject! as RenderBox;
            final at = box.localToGlobal(Offset.zero) & box.size;
            expect(at.overlaps(taken), isFalse, reason: '$screen: ${element.widget} at $at is under $taken');
          }
        }
      }

      clear('Home');
      expect(find.byKey(const Key('open-settings')).hitTestable(), findsOneWidget);
      tabsOf(tester).open(note('Note.md'));
      await tester.pumpAndSettle();
      clear('a note');
      await tester.tap(find.byKey(const Key('back-to')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('back-to')), findsNothing, reason: 'the words lead back too');
      for (final screen in ['todo', 'calendar']) {
        await tester.tap(find.byKey(Key('nav-$screen')));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        clear(screen);
      }
    });
  }
}
