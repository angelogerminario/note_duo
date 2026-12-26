// A page's body runs to the screen's edges, its bars keep the safe area (on
// the iPhone Duo a note stopped short of the screen's right side, a strip the
// system keeps for its home indicator, folded and unfolded; internal 407). On the unfolded Duo
// the bars also keep clear of its rounded corners where the page meets the screen's side.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/features/outline/outline.dart';
import 'package:note_duo/platform/vertical_bar.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../layout_rules.dart';
import 'sidebar_corner_test.dart' show safeArea;
import 'support.dart';

/// A phone with the Duo's insets: the clock and the camera at the top, an empty strip on
/// the right.
const screen = Size(420, 880);
const top = 54.0, right = 34.0;

/// The Duo's camera in its top right corner.
final class _Camera implements VerticalBar {
  _Camera(this.size, this.strip);
  final Size size;
  final double strip;
  @override
  Future<void> allow(bool allowed) async {}
  @override
  Stream<CameraPlace> camera() =>
      Stream.value(CameraPlace(CameraEdge.trailing, EdgeInsets.fromLTRB(2, 26, strip, size.height - 70)));
}

Future<void> duoInsets(WidgetTester tester) async {
  final ratio = tester.view.devicePixelRatio;
  tester.view.padding = FakeViewPadding(top: top * ratio, right: right * ratio);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a note and its text run to the right edge; the bars keep the safe area', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'A.md': 'Some text'}), alphaOpen(), size: screen);
    await duoInsets(tester);
    tabsOf(tester).open(note('A.md'));
    await tester.pumpAndSettle();
    final editor = find.byType(NoteEditor);
    expect(tester.getRect(editor).right, screen.width, reason: 'into the strip');
    final sides = tester
        .widget<SliverPadding>(find.descendant(of: editor, matching: find.byType(SliverPadding)).first)
        .padding
        .resolve(TextDirection.ltr);
    expect(sides.right, sides.left, reason: 'the text as near the right edge as the left: the strip is used');
    // A phone's ‹ and ⋯ keep clear of the strip, on the screen and in
    // reach; the bar of screens only on Home (internal 1181); the text under the clock.
    expectOnScreen(tester, find.byKey(const Key('phone-buttons')));
    expectHittable(tester, find.byKey(const Key('phone-more')));
    expect(
      tester.getRect(find.byKey(const Key('phone-more'))).right,
      lessThanOrEqualTo(screen.width - right),
      reason: '⋯ clear of the strip',
    );
    expect(find.byKey(const Key('screen-bar')), findsNothing);
    expect(tester.getRect(find.text('Some text')).top, greaterThanOrEqualTo(top), reason: 'under the clock');
    await closeApp(tester);
  });

  /// The tab row's content and the page bar's first button, with the sidebar hidden, on a
  /// screen of [display] showing a full-screen window.
  Future<(Rect, Rect, Rect)> sidebarHidden(WidgetTester tester, Size display) async {
    tester.view.display.size = display * 2;
    await pumpNoteDuo(tester, await hostWith({'A.md': 'Some text'}), alphaOpen(), size: display);
    tester.view.padding = FakeViewPadding(top: 24 * tester.view.devicePixelRatio);
    tabsOf(tester).open(note('A.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    return (
      tester.getRect(find.byKey(const Key('tab-strip'))),
      tester.getRect(find.byKey(const Key('toggle-sidebar'))),
      tester.getRect(find.byType(NoteEditor)),
    );
  }

  testWidgets('the unfolded Duo, its sidebar hidden: the bars keep clear of its rounded corners', (
    tester,
  ) async {
    addTearDown(tester.view.display.reset);
    const duo = Size(951, 669);
    final (tabs, toggle, editor) = await sidebarHidden(tester, duo);
    expect(tabs.left, greaterThanOrEqualTo(16), reason: 'the tabs clear of the top left corner');
    expect(tabs.right, lessThanOrEqualTo(duo.width - 16), reason: 'and of the top right one');
    expect(toggle.left, greaterThanOrEqualTo(16), reason: 'the page bar too');
    expect((editor.left, editor.right), (0, duo.width), reason: 'the text still runs to the edges');
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('an iPad, its sidebar hidden: the bars meet the screen’s sides, as before', (tester) async {
    addTearDown(tester.view.display.reset);
    final (tabs, toggle, _) = await sidebarHidden(tester, const Size(1194, 834));
    expect(tabs.left, 0);
    expect(toggle.left, lessThan(16));
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a canvas runs to the right edge', (tester) async {
    final files = {'Board.canvas': '{"nodes":[],"edges":[]}'};
    await pumpNoteDuo(tester, await hostWith(files), alphaOpen(), size: screen);
    await duoInsets(tester);
    tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(CanvasBoard)).right, screen.width);
    expect(
      tester.widget<AnimatedOpacity>(find.byKey(const Key('page-top-line'))).opacity,
      1,
      reason: 'the board lies under the bar wherever it is',
    );
    await closeApp(tester);
  });

  for (final (name, size, strip) in [
    ('folded', const Size(461, 669), 84.0),
    ('unfolded', const Size(951, 669), 84.0),
  ]) {
    testWidgets('the $name Duo’s right side comes from the screen’s edge, its tabs clear of the camera', (
      tester,
    ) async {
      final camera = Rect.fromLTRB(size.width - strip, 0, size.width, 76);
      await pumpNoteDuo(
        tester,
        await hostWith({'A.md': '# One\n\nText'}),
        alphaOpen(),
        size: size,
        overrides: [verticalBarProvider.overrideWithValue(_Camera(size, strip))],
      );
      await safeArea(tester, EdgeInsets.only(right: strip, bottom: 34));
      tabsOf(tester).open(note('A.md'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(NoteEditor)));
      container.read(shellProvider.notifier).setInspectorShown(true);
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byKey(const Key('inspector')));
      expect(panel.right, size.width);
      final tabs = find.byKey(const Key('inspector-tab-links'));
      expectOnScreen(tester, tabs);
      expect(tester.getRect(find.byKey(const Key('inspector-tabs'))).overlaps(camera), isFalse);
      expect(
        tester.getRect(find.byType(OutlinePanel)).right,
        greaterThan(camera.left),
        reason: 'the strip is used',
      );
      expect(tester.getRect(find.byType(OutlinePanel)).overlaps(camera), isFalse);
      await closeApp(tester);
    });
  }
}
