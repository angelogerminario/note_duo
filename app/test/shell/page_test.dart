// The page under the tabs on a fake vault: the home list opening notes, back and forward with
// their history menus, the breadcrumb's folder menus and its … in a narrow header, each page
// keeping its place, a note deleted while it is open, and a big note (split in a worker).
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/shell/path_breadcrumb.dart' show foldedCrumbs;
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import 'support.dart';

/// A regular window: the page's header with its path, back and forward (a phone has the one
/// bar instead: internal 1042, `phone_nav_test.dart`).
const _header = Size(1100, 900);

void main() {
  final notes = {
    'Ideas.md': '# Ideas\n\nA list.',
    'Projects/Plan.md': '# Plan\n\nFirst step.\n\n```\ncode\n```',
    'Projects/Budget.md': '# Budget',
    'Projects/Old/Archive.md': '# Archive',
  };

  testWidgets('the home list opens a note in the tab; back and forward', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _header);
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('vault-status')), findsOneWidget);
    expect(find.byKey(const Key('tab-back')), findsNothing, reason: 'nothing to go back to');

    await tester.tap(find.byKey(const ValueKey('home-file-Projects/Plan.md')));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['Plan']);
    expect(pageTitle(tester), 'Plan');
    expect(find.byKey(const ValueKey('crumb-Projects')), findsOneWidget);
    expect(find.text('First step.'), findsOneWidget);
    expect(find.text('code'), findsOneWidget, reason: 'the fences hide away from the caret');

    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-forward')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Plan');
    await press(tester, LogicalKeyboardKey.bracketLeft, meta: true);
    expect(pageTitle(tester), 'Home');
    await press(tester, LogicalKeyboardKey.bracketRight, meta: true);
    expect(pageTitle(tester), 'Plan');
    await press(tester, LogicalKeyboardKey.keyH, meta: true, shift: true);
    expect(pageTitle(tester), 'Home');
    expect(tabTitles(tester), ['Home']);
    await closeApp(tester);
  });

  testWidgets('a long press or right click on back or forward lists the history', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _header);
    tabsOf(tester)
      ..open(note('Ideas.md'))
      ..open(note('Projects/Plan.md'))
      ..open(note('Projects/Budget.md'));
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    final back = find.byKey(const Key('back-menu'));
    final listed = find.descendant(of: back, matching: find.byType(Text));
    expect([for (final e in listed.evaluate()) (e.widget as Text).data], ['Plan', 'Ideas', 'Home']);
    await tester.tap(find.descendant(of: back, matching: find.text('Ideas')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Ideas');

    await tester.tap(find.byKey(const Key('tab-forward')), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    final forward = find.byKey(const Key('forward-menu'));
    expect(find.descendant(of: forward, matching: find.text('Plan')), findsOneWidget);
    await tester.tap(find.descendant(of: forward, matching: find.text('Budget')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Budget');
    expect(tester.widget<ChromeButton>(find.byKey(const Key('tab-forward'))).onPress, isNull);
    await closeApp(tester);
  });

  testWidgets('a folder in the path lists what it holds; picking opens it here', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _header);
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('crumb-Projects')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const Key('folder-menu'));
    final listed = find.descendant(of: menu, matching: find.byType(Text));
    expect([for (final e in listed.evaluate()) (e.widget as Text).data], ['Old', 'Budget', 'Plan']);
    await tester.tap(find.descendant(of: menu, matching: find.text('Budget')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Budget');
    expect(tabTitles(tester), ['Budget']);

    // The vault's own menu: Projects as a submenu of its files, then the notes at the top.
    // (Behind the … where it doesn't fit.)
    final vault = find.byKey(const Key('crumb-vault'));
    if (vault.evaluate().isEmpty) {
      await tester.tap(find.byKey(const Key('crumb-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('path-menu-')));
    } else {
      await tester.tap(vault);
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: menu, matching: find.text('Projects')), findsOneWidget);
    await tester.tap(find.descendant(of: menu, matching: find.text('Ideas')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Ideas');
    expect(find.byKey(const ValueKey('crumb-Projects')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a narrow header: the outer folders behind a …, a menu of them; the name in view', (
    tester,
  ) async {
    const deep = 'Projects/Old/Drafts/A rather long name for a draft.md';
    final host = await hostWith({...notes, deep: '# Draft'});
    // The narrowest regular window, the sidebar beside the page.
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(720, 844));
    Rect rect(Key key) => tester.getRect(find.byKey(key));
    tabsOf(tester).open(note(deep));
    await tester.pumpAndSettle();
    final header = rect(const Key('breadcrumb'));
    expect(rect(const ValueKey('crumb-Projects/Old/Drafts')).right, lessThanOrEqualTo(header.right));
    expect(find.byKey(const Key('crumb-vault')), findsNothing);
    await tester.tap(find.byKey(const Key('crumb-more')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const Key('folder-menu'));
    // The vault first, each folder a step further in.
    var left = 0.0;
    for (final name in ['Alpha', 'Projects', 'Old']) {
      final icon = find.descendant(
        of: find.ancestor(
          of: find.descendant(of: menu, matching: find.text(name)),
          matching: find.byType(MenuSubmenu),
        ),
        matching: find.byType(Icon),
      );
      expect(tester.getTopLeft(icon.first).dx, greaterThan(left), reason: name);
      left = tester.getTopLeft(icon.first).dx;
    }
    // One picked shows what it holds.
    await tester.tap(find.descendant(of: menu, matching: find.text('Projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: menu, matching: find.text('Budget')));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, note('Projects/Budget.md'));

    // With room there is no ….
    tester.view.physicalSize = _header * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crumb-more')), findsNothing);
    expect(find.byKey(const Key('crumb-vault')), findsOneWidget);
    await closeApp(tester);
  });

  test('as few outer crumbs fold as let the rest fit', () {
    int folded(double room) => foldedCrumbs([50, 60, 70], room: room, more: 30);
    expect(folded(180), 0);
    expect(folded(170), 1);
    expect(folded(150), 2);
    expect(folded(99), 3);
    expect(folded(-20), 3, reason: 'the name alone is too long');
    expect(foldedCrumbs([], room: 0, more: 30), 0);
  });

  testWidgets('each page keeps its place across tabs, back and a restart', (tester) async {
    final long = [for (var i = 1; i <= 200; i++) 'Paragraph $i.'].join('\n\n');
    final host = await hostWith({...notes, 'Long.md': long});
    final store = alphaOpen();
    final workspaces = MemoryWorkspaceStore();
    await pumpNoteDuo(tester, host, store, workspaces: workspaces, size: _header);
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    ScrollPosition page() => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const Key('note-view')), matching: find.byType(Scrollable)),
        )
        .position;
    await tester.drag(find.byKey(const Key('note-view')), const Offset(0, -1500));
    await tester.pumpAndSettle();
    final place = page().pixels;
    expect(place, greaterThan(1000));

    await tester.tap(find.byKey(const Key('tab-new')));
    await tester.pumpAndSettle();
    await tester.tap(tabAt(tester, 0));
    await tester.pumpAndSettle();
    expect(page().pixels, place);

    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    expect(page().pixels, place);

    await closeApp(tester);
    await pumpNoteDuo(tester, host, store, workspaces: workspaces, size: _header);
    expect(pageTitle(tester), 'Long');
    expect(page().pixels, place);
    await closeApp(tester);
  });

  testWidgets('a note deleted while open says so, and its tab stays', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.text('A list.'), findsOneWidget);

    await sessionOf(tester).vault.trash(VaultPath('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-missing')), findsOneWidget);
    expect(find.text('“Ideas.md” isn’t in the vault anymore.'), findsOneWidget);
    expect(tabTitles(tester), ['Ideas']);
    await closeApp(tester);
  });

  testWidgets('a note too big to split on the UI isolate opens (split in a worker)', (tester) async {
    final big = List.filled(3000, 'line [[Link]] #tag with ==mark== and `code`').join('\n');
    expect(big.length, greaterThan(splitInIsolateFrom));
    await pumpNoteDuo(tester, await hostWith({'Big.md': big}), alphaOpen());
    tabsOf(tester).open(note('Big.md'));
    for (var i = 0; i < 50 && find.byKey(const Key('note-view')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.byKey(const Key('note-missing')), findsNothing);
    expect(find.byKey(const Key('note-view')), findsOneWidget);
    await closeApp(tester);
  });
}
