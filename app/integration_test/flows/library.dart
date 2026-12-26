// Simulator only (scripts/test-ui.sh) — never run against a real vault. The library
// on the test vault (mock files only): Home's recent notes, the
// sidebar's tree, pinning a folder from its menu, a tag's page, the quick switcher (⌘O) and
// the command palette (⌘P).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FLucideIcons;
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';

import '../support.dart';

/// Widgets keyed `<prefix>…`; [offstage] ones too (rows a sidebar hasn't scrolled to).
Finder _keyed(String prefix, {bool offstage = false}) => find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix),
  skipOffstage: !offstage,
);

/// The open switcher or palette, and its search field.
final Finder _dialog = find.byKey(const Key('command-dialog'));
Finder get _field => find.descendant(of: _dialog, matching: find.byType(EditableText));

Future<void> _escape(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  expect(_dialog, findsNothing);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home, the tree, a pin, a tag, the quick switcher and the palette', (tester) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    await pumpUntil(tester, _keyed('home-file-'));
    await tester.pumpAndSettle();
    expect(homeNew, findsOneWidget);
    await shot(tester, 'library-home');

    // The sidebar: Pinned (empty), the tree, the tags.
    await showSidebar(tester);
    await tester.pumpAndSettle();
    await shot(tester, 'library-sidebar');

    // Pin the Projects folder from its menu (hold, then let go); the rows are tall, it may be
    // under the fold.
    await reveal(tester, find.byKey(const ValueKey('sidebar-file-Projects'), skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Projects')));
    await pumpMenu(tester);
    await shot(tester, 'library-row-menu');
    await tester.tap(find.byKey(const Key('menu-pin')));
    await pumpMenu(tester);
    await tester.pumpAndSettle();
    final pin = find.byKey(const ValueKey('sidebar-pin-Projects'), skipOffstage: false);
    expect(pin, findsOneWidget);
    await tester.ensureVisible(pin); // Pinned is above, out of sight
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sidebar-pin-Projects')));
    await tester.pumpAndSettle();
    await shot(tester, 'library-pinned');

    // The folder's icon and colour: a colour, a searched icon.
    await showSidebar(tester);
    await reveal(tester, find.byKey(const ValueKey('sidebar-file-Projects'), skipOffstage: false));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Projects')));
    await pumpMenu(tester);
    await reveal(tester, find.byKey(const Key('menu-folder-look'))); // a long menu scrolls
    await tester.tap(find.byKey(const Key('menu-folder-look')));
    await tester.pumpAndSettle();
    await shot(tester, 'library-folder-look');
    await tester.tap(find.byKey(const Key('folder-color-green')));
    await tester.enterText(find.byKey(const Key('folder-icon-search')), 'rocket');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-icon-rocket')));
    await tester.pumpAndSettle();
    await shot(tester, 'library-folder-look-picked');
    await closePanel(tester);
    await pumpUntil(
      tester,
      find.byWidgetPredicate((w) => w is Icon && w.icon == FLucideIcons.rocket, skipOffstage: false),
    );
    await tester.pumpAndSettle();
    await shot(tester, 'library-folder-look-tree');

    // A tag's page.
    await tester.ensureVisible(_keyed('sidebar-tag-', offstage: true).first);
    await tester.pumpAndSettle();
    await shot(tester, 'library-tags');
    // A sidebar's NavigationItem is a sliver: tap its label.
    await tester.tap(find.descendant(of: _keyed('sidebar-tag-').first, matching: find.byType(Text)).first);
    await pumpUntil(tester, find.byKey(const Key('tag-page')));
    await tester.pumpAndSettle();
    await shot(tester, 'library-tag-page');

    // ⌘O from the page header's button: titles, then the text of the notes. A phone has no
    // button (Home's field filters in place): its keys, with a keyboard.
    await showPage(tester);
    if (find.byKey(const Key('open-quick-switcher')).hitTestable().evaluate().isNotEmpty) {
      await openFind(tester);
    } else {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
    }
    await shot(tester, 'library-quick-switcher');
    await tester.enterText(_field, 'duo');
    await pumpUntil(tester, _keyed('quick-switcher:'));
    await tester.pumpAndSettle();
    await shot(tester, 'library-quick-switcher-query');
    await _escape(tester);

    // ⌘P from the sidebar's Commands row (a phone has none: internal 1184).
    await showSidebar(tester);
    if (find.byKey(const Key('home-page')).hitTestable().evaluate().isEmpty) {
      await openCommandsFromSidebar(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('command:app.newNote')), findsOneWidget);
      await shot(tester, 'library-palette');
      await _escape(tester);
    }

    // The search: names, then the notes' text, over the page.
    await showSidebar(tester);
    await tester.pumpAndSettle();
    // On a phone it is over Home, which stays until something is typed.
    final field = find.byKey(const Key('home-search'));
    final phone = field.hitTestable().evaluate().isNotEmpty;
    final search = find.byKey(const Key('command-field'));
    await tester.tap(phone ? field : find.byKey(const Key('sidebar-search')));
    await tester.pumpAndSettle();
    await shot(tester, 'library-search-tapped');
    await tester.enterText(search, 'the');
    await pumpUntil(tester, _keyed('quick-switcher'));
    await tester.pumpAndSettle();
    await shot(tester, 'library-sidebar-search');
    if (phone) {
      // Its × leaves the search: Home again.
      await tester.tap(find.byKey(const Key('search-leave')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-leave')), findsNothing);
      expect(find.text('Recent', skipOffstage: false), findsOneWidget);
    } else {
      await _escape(tester);
    }
  });
}
