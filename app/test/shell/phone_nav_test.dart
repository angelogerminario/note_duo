// A phone's layout (internal 1079–1088; the flow of 1177–1184 and the one top of 1187): Home is
// the sidebar's page, a gear on it, the desktop's bar of screens at the bottom; a page has ‹, its
// title and ⋯ at its top and no bar of screens, ⋯ one menu in one order; back is a stack from
// Home (‹ where a page was opened from, else Home: 1218), the left edge goes back; no tabs; a
// canvas keeps a bar at its top; To-do and Calendar keep the bar, ☰ beside it; a page keeps its
// state as the Duo folds.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/editor/note_mode.dart';
import 'package:note_duo/features/calendar/calendar.dart';
import 'package:note_duo/features/library/library.dart';
import 'package:note_duo/features/todo/todo.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/shell/tab_page.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

const _phone = Size(390, 844);

Finder _key(String key) => find.byKey(Key(key));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

/// Whether [finder] can take a tap where it is (not scaled away, not under something).
bool _tappable(Finder finder) => finder.hitTestable().evaluate().isNotEmpty;

void main() {
  final notes = {
    'Ideas.md': '# Ideas\n\nA list.',
    'Projects/Plan.md': '# Plan\n\nFirst step.',
    'Long.md': '# Long\n\n${List.generate(120, (i) => 'Line $i.').join('\n\n')}',
    'Board.canvas': '{"nodes":[],"edges":[]}',
  };

  /// The app at a phone's size, [paths] open in a tab each (the last one active; none: Home).
  Future<void> open(WidgetTester tester, List<String> paths, {double strip = 0}) async {
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      size: _phone,
      overrides: [
        fileViewsProvider.overrideWithValue(const FileViews(canOpen: false, canShare: true)),
      ],
    );
    // An iPhone's status bar and home indicator (and the folded Duo's strip on the right).
    final dpr = tester.view.devicePixelRatio;
    tester.view.padding = FakeViewPadding(top: 47 * dpr, bottom: 34 * dpr, right: strip * dpr);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    final tabs = tabsOf(tester);
    for (final (i, path) in paths.indexed) {
      final kind = VaultPath(path).kind;
      tabs.open(Destination.open(VaultPath(path), kind), newTab: i > 0);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Home is the sidebar’s page, a gear on it, the bar of screens under it, no ☰', (tester) async {
    await open(tester, []);
    expect(_key('tab-row'), findsNothing);
    expect(_key('phone-bar'), findsNothing, reason: 'no phone bar (internal 1079)');
    for (final key in ['open-vaults', 'home-search', 'open-settings']) {
      expect(_tappable(_key(key)), isTrue, reason: key);
    }
    // Search over Recent; + right beside the bar, on its line, clear of it.
    final screens = tester.getRect(_key('screen-bar'));
    final search = tester.getRect(_key('home-search')), plus = tester.getRect(_key('home-new'));
    expect(search.bottom, lessThanOrEqualTo(tester.getRect(find.text('Recent')).top));
    expectHittable(tester, _key('home-search'));
    expect(plus.left, inInclusiveRange(screens.right, screens.right + 24));
    expect(plus.center.dy, moreOrLessEquals(screens.center.dy, epsilon: 1));
    expect(_key('home-more'), findsNothing, reason: 'no ⋯ on Home (internal 1184)');
    expect(_key('phone-tabs'), findsNothing, reason: 'no tabs on a phone (internal 1183)');
    expect(find.text('Recent'), findsOneWidget);
    await tester.scrollUntilVisible(
      _key('files-header'),
      200,
      scrollable: find.descendant(of: _key('home-page'), matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    expect(_key('files-header').hitTestable(), findsOneWidget, reason: 'the Files tree on Home');
    expectAtBottom(tester, _key('screen-bar'), inset: 34);
    for (final key in ['nav-notes', 'nav-todo', 'nav-calendar']) {
      expectHittable(tester, _key(key));
    }
    expect(_tappable(_key('toggle-sidebar')), isFalse, reason: 'Home is the sidebar');
    final bar = tester.getRect(_key('screen-bar'));
    expect(bar.center.dx, moreOrLessEquals(_phone.width / 2, epsilon: 1), reason: 'in the middle');
    expect(_key('phone-buttons'), findsNothing, reason: 'nothing over Home’s top');
    await closeApp(tester);
  });

  testWidgets('the gear opens Settings', (tester) async {
    await open(tester, []);
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    expect(_key('settings-screen'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a note: ‹ and ⋯ at its top, no bar of screens, every button in reach', (tester) async {
    await open(tester, ['Ideas.md']);
    for (final key in ['tab-back', 'phone-more']) {
      expect(_tappable(_key(key)), isTrue, reason: key);
      expectOnScreen(tester, _key(key));
      expectHittable(tester, _key(key));
    }
    final top = tester.getRect(_key('phone-more'));
    expect(top.top, greaterThanOrEqualTo(47), reason: 'under the status bar');
    expect(top.bottom, lessThan(_phone.height / 4), reason: 'at the top');
    expect(tester.getRect(find.text('A list.')).top, greaterThan(top.bottom), reason: 'the page under them');
    expect(_key('screen-bar'), findsNothing, reason: 'the bar of screens only on Home (internal 1181)');
    expect(
      _tappable(_key('toggle-sidebar')),
      isFalse,
      reason: 'no drawer on a phone’s Notes (internal 1179)',
    );
    expect(_tappable(_key('phone-title')), isFalse, reason: 'the name is large in the page');
    await closeApp(tester);
  });

  testWidgets('⋯: one menu in one order, no tabs; on the folded Duo clear of the strip', (tester) async {
    for (final strip in [0.0, 40.0]) {
      await open(tester, ['Projects/Plan.md'], strip: strip);
      final more = tester.getRect(_key('phone-more'));
      expect(more.right, lessThanOrEqualTo(_phone.width - strip), reason: 'clear of the strip ($strip)');
      await tester.tap(_key('phone-more'));
      await tester.pumpAndSettle();
      expectOnScreen(tester, _key('more-menu'));
      final order = [
        'title-menu-folder',
        'more-menu-find',
        'note-mode-livePreview',
        'title-menu-pin',
        'title-menu-rename',
        'title-menu-move',
        'more-menu-more',
        'title-menu-trash',
      ];
      const buttons = ['more-menu-find', 'more-menu-outline', 'more-menu-links', 'title-menu-share'];
      for (final row in [
        buttons,
        ['note-mode-livePreview', 'note-mode-source', 'note-mode-reading'],
      ]) {
        expect({for (final key in row) tester.getCenter(_key(key)).dy}, hasLength(1), reason: 'side by side');
        for (final key in row) {
          expectOnScreen(tester, _key(key));
          expectHittable(tester, _key(key));
        }
      }
      final tops = [for (final key in order) tester.getTopLeft(_key(key)).dy];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: '${order[i]} under ${order[i - 1]}');
      }
      expect(find.text('Alpha › Projects'), findsOneWidget);
      for (final key in ['more-menu-tabs', 'more-menu-forward']) {
        expect(_key(key), findsNothing, reason: key);
      }
      expect(find.descendant(of: _key('more-menu'), matching: find.text('Home')), findsNothing);
      await tester.tap(_key('more-menu-more'));
      await tester.pumpAndSettle();
      for (final key in ['title-menu-duplicate', 'more-menu-new-note']) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: '$key under More');
      }
      await tester.tap(_key('menu-back'));
      await tester.pumpAndSettle();
      expect(_key('title-menu-rename').hitTestable(), findsOneWidget);
      await closeApp(tester);
    }
  });

  testWidgets('⋯ › Move to Trash leaves the page; Undo opens it again', (tester) async {
    await open(tester, ['Projects/Plan.md']);
    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    await tester.tap(_key('title-menu-trash'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());
    expect(await sessionOf(tester).vault.exists(VaultPath('Projects/Plan.md')), isFalse);
    await tester.tap(_key('notice-undo'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, note('Projects/Plan.md'));
    expect(await sessionOf(tester).vault.exists(VaultPath('Projects/Plan.md')), isTrue);
    await tester.pump(const Duration(seconds: 10));
    await closeApp(tester);
  });

  testWidgets('⋯ › Read: the note is read only, the menu says so when it opens again', (tester) async {
    await open(tester, ['Ideas.md']);
    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    await tester.tap(_key('note-mode-reading'));
    await tester.pumpAndSettle();
    expect(_key('more-menu'), findsNothing);
    expect(_container(tester).read(noteModeProvider(VaultPath('Ideas.md'))), NoteMode.reading);
    await closeApp(tester);
  });

  testWidgets('⋯ › Pin, then the folder line: Home, the folder open in its tree', (tester) async {
    await open(tester, ['Projects/Plan.md']);
    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    await tester.tap(_key('title-menu-pin'));
    await tester.pumpAndSettle();
    expect(_container(tester).read(pinsProvider).value?.isPinned(VaultPath('Projects/Plan.md')), isTrue);

    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    expect(find.text('Unpin'), findsOneWidget);
    await tester.tap(_key('title-menu-folder'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>(), reason: 'Home is the sidebar');
    expect(_container(tester).read(expandedFoldersProvider).contains(VaultPath('Projects')), isTrue);
    await closeApp(tester);
  });

  testWidgets('back is a stack from Home: a link stacks, ‹ goes one back, then Home', (tester) async {
    await open(tester, []);
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    tabsOf(tester).open(note('Projects/Plan.md'), from: note('Ideas.md')); // a link in Ideas
    await tester.pumpAndSettle();
    expect(
      [for (final e in workspaceOf(tester).activeTab.history) e.destination.title],
      ['Home', 'Ideas', 'Plan'],
    );
    Finder leads(String to) => find.descendant(of: _key('back-to'), matching: find.text(to));
    expect(leads('Ideas'), findsOneWidget, reason: 'by ‹ the page it goes back to');
    await tester.tap(_key('tab-back'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination.title, 'Ideas');
    expect(leads('Home'), findsOneWidget);
    await tester.tap(_key('back-to'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>(), reason: 'its words go too');
    expect(_key('screen-bar'), findsOneWidget, reason: 'the bar back with Home');

    // From Home, a page's history is Home → that page, whatever came before.
    tabsOf(tester).open(note('Long.md'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.history, hasLength(2));
    expect(workspaceOf(tester).allTabs, hasLength(1), reason: 'no tabs');

    // A page picked another way on a page (the quick switcher): ‹ goes Home (internal 1218).
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(_key('tab-back'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());
    await closeApp(tester);
  });

  testWidgets('folded after the unfolded Duo: the page shown stays; ‹ follows where it came from', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 844));
    final tabs = tabsOf(tester);
    // Unfolded: Ideas, then Plan picked in the sidebar, then Long from a link in Plan; a second
    // tab with Ideas from a link in Long.
    tabs.open(note('Ideas.md'));
    tabs.open(note('Projects/Plan.md'));
    tabs.open(note('Long.md'), from: note('Projects/Plan.md'));
    tabs.open(note('Ideas.md'), newTab: true, from: note('Long.md'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = _phone * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current.title, 'Ideas', reason: 'the page open when folded');
    final titles = <String>[];
    while (workspaceOf(tester).current is! HomeDestination && titles.length < 6) {
      await tester.tap(_key('tab-back'));
      await tester.pumpAndSettle();
      titles.add(workspaceOf(tester).current.title);
    }
    // Long in the first tab, Plan before it there, then Home (not Ideas, picked in the sidebar).
    expect(titles, ['Long', 'Plan', 'Home']);
    await closeApp(tester);
  });

  testWidgets('a page left from before with nothing back: ‹ goes Home', (tester) async {
    await open(tester, ['Ideas.md']);
    // A tab from before the phone's history: only its page.
    _container(tester).read(phoneHistoryProvider.notifier).set(false);
    tabsOf(tester).open(note('Projects/Plan.md'), newTab: true);
    _container(tester).read(phoneHistoryProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.canGoBack, isFalse);
    await tester.tap(_key('tab-back'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());
    await closeApp(tester);
  });

  testWidgets('no Open in New Tab on a phone: a row’s menu leaves it out; a wide window’s has it', (
    tester,
  ) async {
    Future<void> hold(Finder row) async {
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.longPress(row);
      await tester.pumpAndSettle();
    }

    await open(tester, []);
    final row = find.byKey(const ValueKey('sidebar-file-Ideas.md'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(of: _key('home-page'), matching: find.byType(Scrollable)).first,
    );
    await hold(row);
    expect(find.byKey(const Key('menu-rename')), findsOneWidget, reason: 'its menu');
    expect(find.text('Open in New Tab'), findsNothing);
    await closeApp(tester);

    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 800));
    await hold(sidebarRow('sidebar-file-Ideas.md'));
    expect(find.text('Open in New Tab'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the bar keeps its size whatever the Size option (internal 1069)', (tester) async {
    await open(tester, []);
    final bar = tester.getRect(_key('screen-bar'));
    _container(tester).read(appearanceProvider.notifier).change((o) => o.copyWith(size: SizeChoice.desktop));
    await tester.pumpAndSettle();
    expect(SizeScale.of(tester.element(_key('screen-bar'))), 1, reason: 'the desktop sizes');
    expect(tester.getRect(_key('screen-bar')), bar, reason: 'the bar as it was');
    await closeApp(tester);
  });

  testWidgets('on the folded Duo the bar is in the middle of the whole screen', (tester) async {
    await open(tester, [], strip: 40);
    final bar = tester.getRect(_key('screen-bar'));
    expect(
      bar.left,
      moreOrLessEquals(_phone.width - bar.right, epsilon: 1),
      reason: 'as far from both sides',
    );
    await closeApp(tester);
  });

  testWidgets('a note scrolled down shows its title at the top; a tap on it scrolls back up', (
    tester,
  ) async {
    await open(tester, ['Long.md']);
    double line() => tester.widget<AnimatedOpacity>(_key('page-top-line')).opacity;
    expect(_tappable(_key('phone-title')), isFalse);
    expect(line(), 0);
    await tester.dragFrom(const Offset(195, 420), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(line(), 1, reason: 'the page went under the bar');
    expect(_tappable(_key('back-to')), isFalse, reason: 'the title in its place');
    expect(_tappable(_key('phone-title')), isTrue, reason: 'the name went under the edge');
    expect(find.descendant(of: _key('phone-title'), matching: find.text('Long')), findsOneWidget);
    expectClear(tester, _key('phone-title'), _key('phone-more'));
    expect(tester.getCenter(_key('phone-title')).dx, closeTo(_phone.width / 2, 1), reason: 'in the middle');
    await tester.tap(_key('phone-title'));
    await tester.pumpAndSettle();
    expect(_tappable(_key('phone-title')), isFalse, reason: 'back at the top');
    expect(find.text('Line 0.').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('Undo at a note’s top: only while there is something to take back', (tester) async {
    await open(tester, ['Ideas.md']);
    expect(_tappable(_key('page-undo')), isFalse);
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    final document = editor.document, before = document.doc.text;
    document.apply(DocEdit(0, 0, 'New ', const TextSel.collapsed(4)));
    await tester.pumpAndSettle();
    expect(document.doc.text, isNot(before));
    expectOnScreen(tester, _key('page-undo'));
    expectHittable(tester, _key('page-undo'));
    expectClear(tester, _key('page-undo'), _key('phone-more'));
    await tester.tap(_key('page-undo'));
    await tester.pumpAndSettle();
    expect(document.doc.text, before);
    expect(_tappable(_key('page-undo')), isFalse, reason: 'nothing left');
    await closeApp(tester);
  });

  testWidgets('the keyboard sinks the bar', (tester) async {
    await open(tester, []);
    tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(_key('screen-bar'), findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(_key('screen-bar'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('⋯ › Find: its bar at the bottom, ‹ and ⋯ stay', (tester) async {
    await open(tester, ['Ideas.md']);
    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    expect(_key('more-menu-outline'), findsOneWidget);
    await tester.tap(_key('more-menu-find'));
    await tester.pumpAndSettle();
    expect(_key('page-find'), findsOneWidget);
    expectAtBottom(tester, _key('page-find'));
    expect(_tappable(_key('phone-more')), isTrue);
    expect(_tappable(_key('tab-back')), isTrue);
    await closeApp(tester);
  });

  testWidgets('To-do and Calendar: no bar of their own, ☰ beside the bar opens their side', (tester) async {
    await open(tester, []);
    await tester.tap(_key('nav-todo'));
    await tester.pumpAndSettle();
    expect(find.byType(TodoScreen), findsOneWidget);
    expect(_key('phone-bar'), findsNothing);
    expect(_tappable(_key('show-done')), isTrue, reason: 'the header’s buttons');
    await tester.tap(_key('toggle-sidebar'));
    await tester.pumpAndSettle();
    expect(find.byType(TodoSide).hitTestable(), findsOneWidget, reason: 'To-do’s lists in the drawer');
    await tester.tapAt(Offset(_phone.width - 10, 400));
    await tester.pumpAndSettle();

    await tester.tap(_key('nav-calendar'));
    // The Calendar never settles (kalender's clock).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(CalendarScreen), findsOneWidget);
    expect(_tappable(_key('add')), isTrue, reason: 'Calendar’s + in its header');
    expect(_tappable(_key('today')), isTrue);
    await closeApp(tester);
  });

  testWidgets('a canvas: ‹ title ⋯ floating; its toolbar at the bottom ends with undo; ⚙ in ⋯', (
    tester,
  ) async {
    await open(tester, ['Board.canvas']);
    expect(_key('phone-bar'), findsNothing);
    final top = tester.getRect(_key('phone-buttons'));
    expect(top.center.dy, lessThan(_phone.height / 2));
    for (final key in ['tab-back', 'phone-more']) {
      expect(
        find.descendant(of: _key('phone-buttons'), matching: _key(key)),
        findsOneWidget,
        reason: key,
      );
    }
    expect(find.descendant(of: _key('phone-buttons'), matching: find.text('Board')), findsOneWidget);
    final bar = _key('canvas-toolbar');
    expectAtBottom(tester, bar, inset: 34); // as low as the bar of screens
    expectClear(tester, bar, _key('phone-buttons'));
    for (final key in ['canvas-tool-pen', 'canvas-add-menu', 'canvas-undo', 'canvas-redo']) {
      expect(
        find.descendant(of: bar, matching: _key(key)),
        findsOneWidget,
        reason: key,
      );
    }
    expect(
      tester.getCenter(_key('canvas-redo')).dx,
      greaterThan(tester.getCenter(_key('canvas-tool-eraser')).dx),
      reason: 'undo and redo last',
    );
    expect(_key('canvas-settings'), findsNothing, reason: 'no ⚙ on the bar');
    expect(_key('back-edge'), findsNothing, reason: 'the left edge draws');
    expect(_key('toggle-sidebar'), findsNothing, reason: 'no drawer on a phone’s Notes');
    expect(_key('screen-bar'), findsNothing, reason: 'its tools have the bottom');

    await tester.tap(_key('phone-more'));
    await tester.pumpAndSettle();
    expect(_key('more-menu-find'), findsOneWidget);
    expect(_key('more-menu-tabs'), findsNothing);
    await tester.tap(_key('canvas-settings'));
    await tester.pumpAndSettle();
    expect(_key('canvas-background'), findsOneWidget, reason: 'the canvas’s settings');
    expect(_key('canvas-toolbar-position'), findsNothing, reason: 'a phone’s bar stays put');
    await closeApp(tester);
  });

  testWidgets('the left edge goes back on a page, not on Home (internal 1179)', (tester) async {
    await open(tester, ['Ideas.md']);
    tabsOf(tester).open(note('Projects/Plan.md'), from: note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.timedDragFrom(const Offset(4, 400), const Offset(200, 0), const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_key('sidebar-home').hitTestable(), findsNothing, reason: 'no drawer');
    expect(workspaceOf(tester).activeTab.destination.title, 'Ideas', reason: 'gone back');
    await tester.timedDragFrom(const Offset(4, 400), const Offset(200, 0), const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());

    await tester.timedDragFrom(const Offset(4, 400), const Offset(200, 0), const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_key('sidebar-home').hitTestable(), findsNothing, reason: 'nothing to open on Home');
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());
    await closeApp(tester);
  });

  testWidgets('Home’s search field searches in place; what is found opens', (tester) async {
    await open(tester, []);
    await tester.tap(_key('home-search'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('command-field'), 'Plan');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(_key('quick-switcher:Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, note('Projects/Plan.md'));
    await tester.tap(_key('tab-back'));
    await tester.pumpAndSettle();
    expect(_key('home-search').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a page opened slides in over the one left; back, it slides away over the one under', (
    tester,
  ) async {
    await open(tester, ['Ideas.md']);
    // Both pages while they move: the one on top (last) right of its place, the other left.
    Future<void> moving() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final pages = find.byType(TabPage);
      expect(pages, findsNWidgets(2));
      expect(tester.getTopLeft(pages.last).dx, greaterThan(0));
      expect(tester.getTopLeft(pages.first).dx, lessThan(0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(TabPage)).dx, 0);
    }

    tabsOf(tester).open(note('Projects/Plan.md'), from: note('Ideas.md'));
    await moving();
    await tester.tap(_key('tab-back'));
    await moving();
    await closeApp(tester);
  });

  testWidgets('the left edge: the page follows the finger over the one under; let go', (tester) async {
    await open(tester, ['Ideas.md']);
    tabsOf(tester).open(note('Projects/Plan.md'), from: note('Ideas.md'));
    await tester.pumpAndSettle();
    String titleOf(Element page) => (page.widget as TabPage).entry.destination.title;
    Element page(String title) => find.byType(TabPage).evaluate().singleWhere((e) => titleOf(e) == title);
    final plan = tester.state(find.byType(TabPage));

    // Under the finger: Plan moves with it, Ideas under it, coming from the left.
    final swipe = await tester.startGesture(const Offset(4, 400));
    await swipe.moveBy(const Offset(20, 0));
    await swipe.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(find.byType(TabPage), findsNWidgets(2));
    final planX = tester.getTopLeft(find.byElementPredicate((e) => e == page('Plan'))).dx;
    expect(planX, moreOrLessEquals(120, epsilon: 20), reason: 'with the finger');
    expect(tester.getTopLeft(find.byElementPredicate((e) => e == page('Ideas'))).dx, lessThan(0));

    // Back short of half way, slowly: Plan again.
    await swipe.moveBy(const Offset(-90, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current.title, 'Plan');
    expect(tester.state(find.byType(TabPage)), same(plan));
    expect(tester.getTopLeft(find.byType(TabPage)).dx, 0);

    // Past half way: Ideas, the page that showed under the finger.
    final again = await tester.startGesture(const Offset(4, 400));
    await again.moveBy(const Offset(20, 0));
    await again.moveBy(const Offset(220, 0));
    await tester.pump(const Duration(milliseconds: 300));
    final ideas = (page('Ideas') as StatefulElement).state;
    await again.up();
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current.title, 'Ideas');
    expect(find.byType(TabPage), findsOneWidget);
    expect(tester.state(find.byType(TabPage)), same(ideas), reason: 'not built anew');
    expect(tester.getTopLeft(find.byType(TabPage)).dx, 0);
    await closeApp(tester);
  });

  testWidgets('a page keeps its state as the window crosses the phone’s width', (tester) async {
    await open(tester, ['Ideas.md']);
    final state = tester.state(find.byType(TabPage));
    tester.view.physicalSize = const Size(1000, 844) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(_key('tab-row'), findsOneWidget, reason: 'the tabs are back');
    expect(tester.state(find.byType(TabPage)), same(state));
    await closeApp(tester);
  });
}
