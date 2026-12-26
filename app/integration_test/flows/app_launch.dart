// Simulator only (scripts/test-ui.sh) — never run against a real vault. The app's
// folders are a temporary folder in the simulator app's container; the vault is made by the
// developer option from the test vault's files (mock files only).
//
// `--dart-define=SHOTS=true` pauses at each `SHOT:<name>` line it prints, so a script can take
// `xcrun simctl io <id> screenshot` pictures.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/features/files/zoomable_image.dart';
import 'package:note_duo/pdf/pdf_board.dart';
import 'package:note_duo/services/services.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first launch → a mock vault → switch vaults → Settings → the gallery', (tester) async {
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
    await shot(tester, 'first-launch');

    await createMockVault(tester);
    final notes = await mockFileCount();
    await showPage(tester);
    await pumpUntilIndexed(tester, notes);
    expect(Directory('${dirs.documents}/Vault/.noteduo').existsSync(), isTrue);
    expect(File(dirs.indexPath((await _current(tester)).id)).existsSync(), isTrue);
    await shot(tester, 'vault-home');

    await showSidebar(tester);
    await shot(tester, 'vault-sidebar');
    // A folder opens with its rows growing in (and closes again).
    final daily = find.byKey(const ValueKey('sidebar-file-Daily'));
    await tapVisible(tester, daily);
    await tester.pumpAndSettle();
    await shot(tester, 'vault-sidebar-folder');
    await tapVisible(tester, daily);
    await tester.pumpAndSettle();
    // A file opens in its viewer: the test vault's PDF to write on (PDFium), its picture to zoom.
    final demo = find.byKey(const ValueKey('sidebar-file-Demo'));
    await tapVisible(tester, demo);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('sidebar-file-Demo/Files')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('sidebar-file-Demo/Files/Book.pdf')));
    await pumpUntil(tester, find.byType(PdfBoard));
    await tester.pump(const Duration(seconds: 1)); // PDFium draws the page
    expect(find.byKey(const Key('file-cant-show')), findsNothing);
    // Share is the header's button, or on a phone in ⋯'s menu (internal 1187).
    final header = find.byKey(const Key('page-bar')).evaluate().isNotEmpty;
    expect(find.byKey(Key(header ? 'file-share' : 'phone-more')), findsOneWidget);
    await shot(tester, 'file-pdf');
    await showSidebar(tester);
    // The tree keeps the open file's row in sight: the picture's, just above, may be off screen.
    await tapVisible(
      tester,
      find.byKey(const ValueKey('sidebar-file-Demo/Files/Black logo.png'), skipOffstage: false),
    );
    await pumpUntil(tester, find.byType(ZoomableImage));
    await tester.pump(const Duration(seconds: 1)); // decoded
    expect(find.byKey(const Key('file-cant-show')), findsNothing);
    await shot(tester, 'file-image');
    // Back to the PDF, then Home (the vault comes back to its last page when it opens again). A
    // phone's picture was opened from Home: back is Home (internal 1177).
    await tester.tap(find.byKey(const Key('tab-back')));
    if (header) {
      await pumpUntil(tester, find.byType(PdfBoard));
      await tester.tap(find.byKey(const Key('tab-back')));
    } else {
      await pumpUntil(tester, find.byKey(const Key('home-page')));
    }
    await pumpUntilIndexed(tester, notes);
    // A note: on a phone its name large at its top (internal 1072) and ⋯'s menu over the bar
    // (internal 1073).
    await showSidebar(tester);
    await tapVisible(tester, find.byKey(const ValueKey('sidebar-file-Demo/Text.md'), skipOffstage: false));
    await tester.pumpAndSettle();
    await shot(tester, 'note');
    if (find.byKey(const Key('phone-more')).evaluate().isNotEmpty) {
      await pumpUntil(tester, find.byKey(const Key('note-heading-title')));
      await tester.tap(find.byKey(const Key('phone-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more-menu')), findsOneWidget);
      await shot(tester, 'note-more');
      await tester.tapAt(const Offset(20, 200));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('tab-back')));
    await pumpUntilIndexed(tester, notes);
    await showSidebar(tester);
    await tapVisible(tester, find.byKey(const ValueKey('sidebar-file-Demo'), skipOffstage: false));
    await tester.pumpAndSettle();
    // The vault's name opens the vault list (its header: the page's title and a round ×); a
    // phone's is at Home's top, which the tree's rows scrolled away.
    await sidebarToTop(tester);
    await tester.tap(find.byKey(const Key('open-vaults')));
    await pumpUntil(tester, find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    await shot(tester, 'vault-panel');
    await tester.tap(find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    await shot(tester, 'add-vault');
    await tapVisible(tester, find.byKey(const Key('vault-kind-builtIn')));
    await tester.pumpAndSettle();
    await shot(tester, 'add-vault-this-device');
    // An empty one: the switch for the test vault stays on until the app quits.
    ProviderScope.containerOf(
      tester.element(find.byType(NoteDuoApp)),
    ).read(generatedNotesProvider.notifier).set(false);
    await tester.pump();
    await tester.enterText(find.byKey(const Key('vault-name')), 'Second');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Return creates it
    await pumpUntil(tester, find.text('Second'));
    await tester.pumpAndSettle(); // the panel closes
    await showPage(tester);
    await pumpUntilIndexed(tester, 0);

    await showSidebar(tester);
    await sidebarToTop(tester);
    await tester.tap(find.byKey(const Key('open-vaults')));
    await pumpUntil(tester, find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vault').last);
    await tester.pumpAndSettle();
    await showPage(tester);
    await pumpUntilIndexed(tester, notes);
    await tester.pumpAndSettle();
    expect((await _current(tester)).name, 'Vault');

    // Settings from the sidebar's round button: the vault, Folders, the appearance; the gallery.
    await showSidebar(tester);
    await openSettingsFromSidebar(tester);
    await pumpUntil(tester, find.byKey(const Key('settings-screen')));
    await tester.pumpAndSettle();
    // A list of rows opening pages on a phone (Back returns to it), a window with a sidebar of
    // pages on a big screen.
    final wide = tester.any(find.byKey(const Key('settings-sidebar')));
    Future<void> openPage(String page, {String? row}) async {
      await tapVisible(
        tester,
        wide
            ? find.descendant(of: find.byKey(Key('settings-nav-$page')), matching: find.byType(Icon)).first
            : find.byKey(Key('settings-${row ?? page}')),
      );
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      if (wide) return;
      await tapVisible(tester, find.byKey(const Key('settings-back')));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const Key('settings-contents')), findsOneWidget);
    await shot(tester, 'settings');
    await openPage('vault', row: 'folders');
    await shot(tester, 'settings-folders');
    await back();
    // Settings › Appearance: Dark and another theme, a tap each.
    await openPage('appearance');
    await shot(tester, 'settings-appearance');
    await tapVisible(tester, find.byKey(const Key('theme-mode-2'))); // Dark
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('theme-card-builtin:cyberpunk')));
    await tester.pumpAndSettle();
    await shot(tester, 'settings-dark');
    await tester.pumpAndSettle();
    expect(File('${dirs.support}/preferences.json').readAsStringSync(), contains('cyberpunk'));
    // Reset to Defaults, under the sections: the stock look again (light, Duo).
    await tapVisible(tester, find.byKey(const Key('theme-reset')));
    await tester.pumpAndSettle();
    await shot(tester, 'settings-reset');
    expect(File('${dirs.support}/preferences.json').readAsStringSync(), isNot(contains('cyberpunk')));
    await back();
    if (wide) await openPage('about');
    await tapVisible(tester, find.byKey(const Key('open-gallery')));
    await pumpUntil(tester, find.byKey(const Key('design-gallery')));
    await tester.pumpAndSettle();
    final gallery = find
        .descendant(of: find.byKey(const Key('design-gallery')), matching: find.byType(Scrollable))
        .first;
    // From the page's top: its parts are built as they come near, in an order of its own.
    Future<void> showInGallery(Finder finder) async {
      tester.state<ScrollableState>(gallery).position.jumpTo(0);
      await tester.pump();
      await tester.scrollUntilVisible(finder, 300, scrollable: gallery, maxScrolls: 200);
      await tester.pumpAndSettle();
    }

    await showInGallery(find.byKey(const Key('open-sheet')));
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    await shot(tester, 'gallery-sheet');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await showInGallery(find.text('A card'));
    await tester.longPress(find.text('A card'));
    await pumpMenu(tester);
    await shot(tester, 'gallery-context-menu');
    await tester.tapAt(const Offset(20, 80));
    await pumpMenu(tester);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

Future<VaultRecord> _current(WidgetTester tester) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
  return (await container.read(vaultRegistryProvider.future)).current!;
}
