// The quick switcher (⌘O) and the command palette (⌘P): recent notes, fuzzy titles, full-text
// hits, Create “query”, ↵ for the first row; the palette's commands as they apply. Mock files
// in memory.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FItem, FLucideIcons;
import 'package:note_duo/features/search/search.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

Finder _item(String key) => find.byKey(ValueKey(key));

/// The open switcher or palette.
final Finder _dialog = find.byKey(const Key('command-dialog'));

/// Types [text] and lets the debounced query answer.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.descendant(of: _dialog, matching: find.byType(EditableText)), text);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

/// Whether the row [key] is the active one (filled; ↵ runs it).
bool _active(WidgetTester tester, String key) => tester.widget<FItem>(_item(key)).selected;

void main() {
  final notes = {
    'Ideas.md': '# Ideas\n\nA zebra crossing, see [[Plan]].',
    'Projects/Plan.md': '# Plan\n\nThe roadmap.',
    'Projects/Budget.md': '---\naliases: [Money]\n---\n# Budget',
    'Archive/Old.md': '# Old',
  };

  group('rankCommands', () {
    AppCommand command(String title) => AppCommand(id: title, title: title, icon: FLucideIcons.x, run: () {});
    final commands = [command('New Note'), command('New Tab'), command('Close Tab'), command('Go Home')];
    List<String> ranked(String? query) => [for (final c in rankCommands(commands, query)) c.title];

    test('an empty query keeps the order', () {
      expect(ranked(null), ['New Note', 'New Tab', 'Close Tab', 'Go Home']);
      expect(ranked('  '), ['New Note', 'New Tab', 'Close Tab', 'Go Home']);
    });

    test('a query keeps the matches, best first', () {
      expect(ranked('close'), ['Close Tab']);
      expect(ranked('tab'), ['New Tab', 'Close Tab']);
      expect(ranked('home').first, 'Go Home');
      expect(ranked('ntab').first, 'New Tab');
      expect(ranked('xyz'), isEmpty);
    });
  });

  testWidgets('⌘O lists recent notes, finds by title, alias and text, ↵ opens the first', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    expect(find.text('Find or create a note'), findsOneWidget);
    expect(find.descendant(of: _dialog, matching: find.text('Recent')), findsOneWidget);
    expect(_item('quick-switcher:Projects/Plan.md'), findsOneWidget);
    expect(_item('quick-switcher-create'), findsNothing, reason: 'nothing typed');

    await _type(tester, 'money');
    expect(_item('quick-switcher:Projects/Budget.md'), findsOneWidget, reason: 'by its alias');
    await _type(tester, 'zebra');
    expect(find.text('In notes'), findsOneWidget);
    expect(_item('quick-switcher-hit:Ideas.md'), findsOneWidget, reason: 'by its text');

    // ↓ and ↑ move the active row (wrapping), ↵ runs it.
    await _type(tester, 'plan');
    expect(_active(tester, 'quick-switcher:Projects/Plan.md'), isTrue, reason: 'the first row');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(_active(tester, 'quick-switcher:Projects/Plan.md'), isFalse);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(_active(tester, 'quick-switcher:Projects/Plan.md'), isTrue);

    await _type(tester, 'bud');
    await press(tester, LogicalKeyboardKey.enter);
    expect(_dialog, findsNothing);
    expect(pageTitle(tester), 'Budget');
    expect(workspaceOf(tester).tabs, hasLength(1));
  });

  testWidgets('Home’s search button opens the switcher; a hit opens; Create makes the note', (tester) async {
    // The header's 🔍 (a phone's Home has the library's search field instead: internal 1085).
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 800));
    await tester.tap(find.byKey(const Key('open-quick-switcher')));
    await tester.pumpAndSettle();
    await _type(tester, 'roadmap');
    await tester.tap(_item('quick-switcher-hit:Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Plan');

    // On a note the button finds in the note: ⌘O.
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await _type(tester, 'plan');
    expect(_item('quick-switcher-create'), findsNothing, reason: 'a note has that title');
    await _type(tester, 'Fresh idea');
    expect(find.text('Create “Fresh idea”'), findsOneWidget);
    await tester.tap(_item('quick-switcher-create'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Fresh idea');
    expect(await sessionOf(tester).vault.readText(VaultPath('Fresh idea.md')), '# Fresh idea\n\n');
  });

  testWidgets('a read-only vault offers no Create', (tester) async {
    const picked = VaultRecord(
      id: 'a',
      kind: VaultKind.folder,
      name: 'Alpha',
      folderName: 'Alpha',
      bookmark: 'bm',
    );
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
    );
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await _type(tester, 'Fresh idea');
    expect(_item('quick-switcher-create'), findsNothing);
  });

  testWidgets('⌘P lists the commands that apply, ranked as typed, and runs one', (tester) async {
    // Tabs and the sidebar's Commands: a computer's (a phone has neither, internal 1183, 1184).
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 800));
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    expect(find.text('Type a command'), findsOneWidget);
    expect(_item('command:app.newNote'), findsOneWidget);
    expect(_item('command:app.reopenTab'), findsNothing, reason: 'no tab was closed');
    expect(_item('command:file.rename'), findsNothing, reason: 'Home is open');
    await tester.tap(_item('command:app.newTab'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).tabs, hasLength(2));

    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    await tester.tap(sidebarRow('sidebar-commands'));
    await tester.pumpAndSettle();
    expect(_item('command:app.nextTab'), findsOneWidget);
    await _type(tester, 'renam');
    expect(find.text('Rename “Plan”…'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(_dialog, findsNothing);
    expect(find.byKey(const Key('rename-field')), findsOneWidget);
  });

  testWidgets('kinds: how many of each, a tap or Tab shows only those; files of every kind by name', (
    tester,
  ) async {
    await pumpNoteDuo(
      tester,
      await hostWith({
        for (var i = 1; i <= 7; i++) 'Garden $i.md': '# Garden $i',
        'Shopping.md': '# Shopping\n\nSeeds for the garden.',
        'Garden map.canvas': '{"nodes":[],"edges":[]}',
        'Pictures/Garden.png': 'x',
      }),
      alphaOpen(),
      size: const Size(1100, 800),
    );
    Finder filter(String id) => _item('command-filter-$id');
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    expect(filter('names'), findsNothing, reason: 'nothing typed');
    await _type(tester, 'garden');
    expect(find.descendant(of: filter('names'), matching: find.text('9')), findsOneWidget);
    expect(filter('canvas'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${w.key}'.contains('quick-switcher:')),
      findsNWidgets(5),
      reason: 'the best names, then the notes that say it',
    );
    expect(_item('quick-switcher-hit:Shopping.md'), findsOneWidget);

    await tester.tap(filter('names'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${w.key}'.contains('quick-switcher:')),
      findsNWidgets(9),
    );
    expect(_item('quick-switcher:Pictures/Garden.png'), findsOneWidget);
    expect(_item('quick-switcher-hit:Shopping.md'), findsNothing);
    await press(tester, LogicalKeyboardKey.tab);
    expect(_item('quick-switcher-hit:Shopping.md'), findsOneWidget, reason: 'In notes');
    expect(_item('quick-switcher:Garden map.canvas'), findsNothing);
    await press(tester, LogicalKeyboardKey.tab); // Notes
    expect(_item('quick-switcher:Garden map.canvas'), findsNothing);
    await press(tester, LogicalKeyboardKey.tab);
    expect(_item('quick-switcher:Garden map.canvas'), findsOneWidget, reason: 'Canvases');
    await press(tester, LogicalKeyboardKey.enter);
    expect(workspaceOf(tester).activeTab.destination.path, VaultPath('Garden map.canvas'));
    await closeApp(tester);
  });

  testWidgets('⌘P in columns: the file’s commands beside Go to, the arrows go across', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 800));
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    expect(find.text('This file · Plan'), findsOneWidget);
    final file = tester.getRect(_item('command:file.rename')), go = tester.getRect(_item('command:app.home'));
    expect(file.right, lessThanOrEqualTo(go.left), reason: 'side by side');
    expect(_item('command:app.newNote').hitTestable(), findsOneWidget, reason: 'New without scrolling');
    final keys = {
      for (final w in tester.widgetList<FItem>(find.descendant(of: _dialog, matching: find.byType(FItem))))
        if (w.key case final ValueKey<String> key) key.value,
    };
    expect(keys, containsAll(['command:file.copyPath', 'command:app.newTab', 'command:file.trash']));
    String active() =>
        (tester
                    .widgetList<FItem>(find.descendant(of: _dialog, matching: find.byType(FItem)))
                    .singleWhere((w) => w.selected)
                    .key!
                as ValueKey<String>)
            .value;
    final first = active();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(active(), isNot(first));
    expect(tester.getTopLeft(_item(active())).dy, tester.getTopLeft(_item(first)).dy);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(active(), first);

    await _type(tester, 'trash');
    expect(find.text('Move “Plan” to Trash'), findsOneWidget, reason: 'typed: one list, the whole title');
    expect(find.text('Go to'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a phone: a sheet with a title, its rows down to the keyboard', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(393, 852));
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    expect(_item('app-sheet'), findsOneWidget);
    expect(find.text('Search'), findsWidgets);
    tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await _type(tester, 'plan');
    final list = tester.getRect(
      find.ancestor(
        of: _item('quick-switcher:Projects/Plan.md'),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(list.bottom, lessThanOrEqualTo(852 - 300 + 1));
    expect(list.bottom, greaterThan(852 - 300 - 60));
    await tester.tap(_item('quick-switcher:Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination.path, VaultPath('Projects/Plan.md'));
    await closeApp(tester);
  });
}
