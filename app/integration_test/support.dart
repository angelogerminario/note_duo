import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart' show FloatingNavBar;
import 'package:note_duo/features/setup/setup_flow.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/services/test_vault.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/planner.dart' show dayOnly;

/// No notifications in the flows: the system's question would come up over the app.
final noNotifications = notificationsProvider.overrideWithValue(const NoNotifications());

const shots = bool.fromEnvironment('SHOTS');

/// With `--dart-define=SHOTS=true`: prints `SHOT:<name>` and waits, so a script watching the
/// log can take `xcrun simctl io <id> screenshot` pictures.
Future<void> shot(WidgetTester tester, String name) async {
  if (!shots) return;
  await tester.pump();
  // ignore: avoid_print
  print('SHOT:$name');
  await Future<void>.delayed(const Duration(seconds: 3));
}

/// How many files the test vault holds: all but the hidden ones (its folders' looks).
Future<int> mockFileCount() async => testVaultFiles(
  dayOnly(DateTime.now()),
  await loadTestVault(),
).keys.where((p) => !p.split('/').any((part) => part.startsWith('.'))).length;

/// Pumps until [finder] finds something (real time: the index works in its isolate).
Future<void> pumpUntil(WidgetTester tester, Finder finder, {int seconds = 60}) async {
  for (var i = 0; i < seconds * 10 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

/// Waits until the vault's [files] are indexed, as Home's last line says (the vault's status):
/// a phone's Home holds the whole tree above it (internal 1085), so it scrolls to the end while
/// it waits (the line is built only there), then back to the top.
Future<void> pumpUntilIndexed(WidgetTester tester, int files) async {
  // "93 notes · 38 files": together they are every file of the vault.
  final line = find.byWidgetPredicate(
    (w) =>
        w is Text &&
        w.key == const Key('vault-indexed') &&
        RegExp(r'\d+').hasMatch(w.data!) &&
        RegExp(r'\d+').allMatches(w.data!).fold(0, (sum, m) => sum + int.parse(m[0]!)) == files,
    description: 'the notes and files of $files',
    skipOffstage: false,
  );
  final home = find.byKey(const Key('home-page'));
  ScrollPosition? position() => home.evaluate().isEmpty
      ? null
      : tester
            .state<ScrollableState>(find.descendant(of: home.first, matching: find.byType(Scrollable)).first)
            .position;
  for (var i = 0; i < 600 && line.evaluate().isEmpty; i++) {
    final p = position();
    if (p != null && p.pixels < p.maxScrollExtent) p.jumpTo(p.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(line, findsWidgets);
  position()?.jumpTo(0);
  await tester.pump();
}

/// First launch: a new vault on this device, filled with its files (the
/// developer's switch in Settings › About, set directly here).
Future<void> createMockVault(WidgetTester tester) async {
  final kind = find.byKey(const Key('vault-kind-builtIn'));
  ProviderScope.containerOf(tester.element(kind)).read(generatedNotesProvider.notifier).set(true);
  await tapVisible(tester, kind);
  await pumpUntil(tester, find.byKey(const Key('vault-create')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('vault-create')));
  await passSetup(tester);
}

/// The first setup, where there is one: as it is, and nothing asked of the system.
Future<void> passSetup(WidgetTester tester) async {
  final app = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
  await pumpUntil(tester, find.byWidgetPredicate((w) => w is SetupFlow || w is WorkspaceScreen));
  for (SetupStep? step; (step = app.read(firstSetupProvider)) != null;) {
    final button = find.byKey(
      Key(step == SetupStep.simple ? 'setup-simple-next' : 'setup-${step!.name}-other'),
    );
    await pumpUntil(tester, button);
    await tester.pumpAndSettle();
    await tapVisible(tester, button);
    for (var i = 0; i < 50 && app.read(firstSetupProvider) == step; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  await tester.pumpAndSettle();
}

/// Scrolls [finder] into view (the phone is short), then taps it, once a notice with its Undo that
/// is over it has gone by itself (8 s).
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  for (var i = 0; i < 100 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.tap(finder);
  await tester.pump();
}

/// Scrolls [finder] into view; in the sidebar and on a phone's Home (the sidebar's page), whose rows
/// are built lazily (one far off isn't there to find), goes down the list from its top until it is.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  final sidebar = find.byKey(const Key('sidebar-list')).hitTestable();
  final inSidebar = sidebar.evaluate().isNotEmpty && finder.describeMatch(Plurality.one).contains('sidebar-');
  final list = inSidebar ? sidebar : find.byKey(const Key('home-page')).hitTestable();
  if (finder.evaluate().isEmpty && list.evaluate().isNotEmpty) {
    if (inSidebar) await sidebarToTop(tester);
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.descendant(of: list.first, matching: find.byType(Scrollable)).first,
    );
  }
  // In the middle: at the top the tree keeps its open folder's row over the rows.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

/// What Home makes things with: its tiles, or a phone's + beside the bar of screens.
final homeNew = find.byWidgetPredicate(
  (w) => w.key == const Key('home-new-tiles') || w.key == const Key('home-new'),
);

const _scrim = Key('reveal-scrim');

/// The page: its header's ‹ (a phone's floating one), or Home (a phone's opens without one).
final _page = find.byWidgetPredicate(
  (w) => w.key == const Key('tab-back') || w.key == const Key('home-page'),
);

/// The page in sight: the app opens on it (internal 1089; a phone's Home is the sidebar's page),
/// and a drawer left over it closes with a tap on the page beside it, opening nothing.
Future<void> showPage(WidgetTester tester) async {
  await pumpUntil(tester, _page);
  await tester.pump(const Duration(milliseconds: 600)); // a drawer coming out has settled
  if (_page.hitTestable().evaluate().isNotEmpty) return;
  final scrim = tester.getRect(find.byKey(_scrim));
  await tester.tapAt(Offset(scrim.right - 20, scrim.center.dy));
  await tester.pumpAndSettle();
  expect(_page.hitTestable(), findsWidgets);
}

/// Scrolls Notes' sidebar list back to its top, where Home, Commands and Settings are (its rows
/// are built lazily: scrolled down to the tags, they aren't there to find); on a phone's Home
/// (the sidebar's page, internal 1085) to the vault's row with its Commands and Settings.
Future<void> sidebarToTop(WidgetTester tester) async {
  final sidebar = find.byKey(const Key('sidebar-list')).hitTestable();
  final list = sidebar.evaluate().isNotEmpty ? sidebar : find.byKey(const Key('home-page'));
  await pumpUntil(tester, list);
  tester
      .state<ScrollableState>(find.descendant(of: list.first, matching: find.byType(Scrollable)).first)
      .position
      .jumpTo(0);
  await tester.pumpAndSettle();
}

/// Opens Settings from its row in Notes' sidebar (the sidebar shown, internal 1015), or a
/// phone Home's gear (internal 1184).
Future<void> openSettingsFromSidebar(WidgetTester tester) =>
    _sidebarAction(tester, 'open-settings', 'Settings');

/// Opens the palette from Commands in Notes' sidebar (a phone has none: internal 1184).
Future<void> openCommandsFromSidebar(WidgetTester tester) =>
    _sidebarAction(tester, 'sidebar-commands', 'Commands', item: 'open-commands');

Future<void> _sidebarAction(WidgetTester tester, String row, String label, {String? item}) async {
  await sidebarToTop(tester);
  final text = find.descendant(of: find.byKey(ValueKey(row)), matching: find.text(label)).hitTestable();
  if (text.evaluate().isNotEmpty) return tester.tap(text.first);
  // A phone's Home: its gear.
  await tester.tap(find.byKey(ValueKey(item ?? row)).hitTestable().first);
}

/// Shows the sidebar if it is out of sight (under the page, or its column folded away); a
/// phone's Home is its page (internal 1085), and a page over it goes back to it.
Future<void> showSidebar(WidgetTester tester) async {
  await goHome(tester);
  // A phone's Home keeps its place: its vault row (open-vaults) may be scrolled away.
  if (find.byKey(const Key('home-page')).hitTestable().evaluate().isNotEmpty) return;
  if (find.byKey(const Key('open-vaults')).hitTestable().evaluate().isNotEmpty) return;
  await tester.tap(find.byKey(const Key('toggle-sidebar')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('open-vaults')).hitTestable(), findsOneWidget);
}

/// Lets a menu open, scroll or close: pumps 600 ms, past its bloom (420 ms) and a sheet's
/// animation. (`pumpAndSettle` works too.)
Future<void> pumpMenu(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The screens' bar once a vault is open: the sidebar column's (a wide window) or the one under
/// a phone's pages (internal 1079).
final screenSwitch = find.byKey(const Key('screen-bar'), skipOffstage: false);

/// Shows the screens' bar's items on any screen: a phone's under the page (opened from its
/// circle where a note folded it), or the sidebar's column where it is folded away. A phone's
/// canvas or PDF sinks the bar (internal 1082): the drawer's Home row brings it back.
Future<void> showScreenBar(WidgetTester tester) async {
  bool open() => [
    for (final screen in ['notes', 'todo', 'calendar']) find.byKey(Key('nav-$screen')).hitTestable(),
  ].any((item) => item.evaluate().isNotEmpty);
  // A phone's drawer (To-do's, the Calendar's sidebar) is over the bar: a tap beside it, on its
  // scrim (always there, taking taps only while a drawer is out), closes it.
  final scrim = find.byKey(_scrim);
  if (scrim.evaluate().isNotEmpty) {
    final rect = tester.getRect(scrim.first);
    final beside = Offset(rect.right - 20, rect.center.dy);
    final box = tester.renderObject(scrim.first);
    if (tester.hitTestOnBinding(beside).path.any((entry) => entry.target == box)) {
      await tester.tapAt(beside);
      await pumpMenu(tester); // not pumpAndSettle: the Calendar never settles
    }
  }
  if (open()) return;
  await goHome(tester); // a phone's bar is on Home, To-do and Calendar (internal 1181)
  if (open()) return;
  final circle = find.byKey(FloatingNavBar.circleKey).hitTestable();
  if (circle.evaluate().isNotEmpty) {
    await tester.tap(circle);
    // Not pumpAndSettle: the Calendar never settles.
    await pumpMenu(tester);
    if (open()) return;
  }
  final button = find.byKey(const Key('screen-toggle-sidebar')).hitTestable();
  await tester.tap(button.evaluate().isNotEmpty ? button : find.byKey(const Key('toggle-sidebar')));
  await tester.pumpAndSettle();
  final home = find.descendant(of: find.byKey(const Key('sidebar-home')), matching: find.text('Home'));
  if (!open() && home.hitTestable().evaluate().isNotEmpty) {
    await tester.tap(home);
    await tester.pumpAndSettle();
  }
}

/// On a phone, back from the page shown to Home (internal 1178: ‹ goes one back, then Home),
/// where the bar of screens and the sidebar's rows are; nothing elsewhere.
Future<void> goHome(WidgetTester tester) async {
  final home = find.byKey(const Key('home-page')).hitTestable();
  for (var i = 0; i < 10 && home.evaluate().isEmpty; i++) {
    final back = find.descendant(
      of: find.byKey(const Key('phone-buttons')),
      matching: find.byKey(const Key('tab-back')),
    );
    if (back.hitTestable().evaluate().isEmpty) return;
    await tester.tap(back.first);
    await pumpMenu(tester); // the morph to the page under it
    await tester.pumpAndSettle();
  }
}

/// Goes to [screen] (`notes`, `todo`, `calendar`) on the bar.
Future<void> goToScreen(WidgetTester tester, String screen) async {
  await showScreenBar(tester);
  await tester.tap(find.byKey(Key('nav-$screen')));
  if (screen != 'calendar') {
    await tester.pumpAndSettle();
    return;
  }
  // kalender's clock (Week, with room) keeps pumpAndSettle going: the morph's time instead.
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Closes the open panel (`openPanel`): a sheet's × on a phone, the window's on a big screen.
Future<void> closePanel(WidgetTester tester) async {
  final sheet = find.byKey(const Key('sheet-close'));
  await tester.tap(sheet.evaluate().isNotEmpty ? sheet : find.byKey(const Key('floating-window-close')));
  await tester.pumpAndSettle();
}

/// Find in the page: the header's 🔍, or on a phone ⋯ › Find (a canvas's or a PDF's title menu:
/// internal 1047, 1082); on Home the quick switcher.
Future<void> openFind(WidgetTester tester) async {
  final button = find.byKey(const Key('open-quick-switcher')).hitTestable();
  if (button.evaluate().isNotEmpty) {
    await tester.tap(button);
  } else {
    final more = find.byKey(const Key('phone-more')).hitTestable();
    await tester.tap(more.evaluate().isNotEmpty ? more : find.byKey(const Key('phone-title')));
    await pumpMenu(tester);
    await tester.tap(find.byKey(const Key('more-menu-find')));
  }
  await tester.pumpAndSettle();
}
