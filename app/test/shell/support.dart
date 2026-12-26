import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FSidebarItem;
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../bootstrap/support.dart';

export '../bootstrap/support.dart';

/// A host whose vault "Alpha" (id `a`) holds [notes] (path → text).
Future<FakeVaultHost> hostWith(Map<String, String> notes) async {
  final host = FakeVaultHost();
  final fs = host.files['a'] = MemoryFileSystem();
  for (final MapEntry(key: path, value: text) in notes.entries) {
    final slash = path.lastIndexOf('/');
    if (slash > 0) await fs.createFolder(path.substring(0, slash));
    await fs.write(path, utf8.encode(text));
  }
  return host;
}

/// A vault list with Alpha open.
MemoryVaultRegistryStore alphaOpen() => MemoryVaultRegistryStore(const VaultList([vaultA], 'a'));

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

/// The workspace's notifier, to set up tabs without going through the UI.
WorkspaceNotifier tabsOf(WidgetTester tester) => containerOf(tester).read(workspaceProvider.notifier);

Workspace workspaceOf(WidgetTester tester) => containerOf(tester).read(workspaceProvider).requireValue;

VaultSession sessionOf(WidgetTester tester) => containerOf(tester).read(openVaultProvider).requireValue!;

NoteDestination note(String path) => NoteDestination(VaultPath(path));

/// A row of the sidebar by its key, to tap (its rows are slivers: the row's text is what a
/// tap can aim at).
Finder sidebarRow(String key) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text)).first;

/// Makes a [kind] from a phone's Home: its + beside the bar, then the kind in its menu.
Future<void> newFromHome(WidgetTester tester, String kind) async {
  await tester.tap(find.byKey(const Key('home-new')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('home-new-$kind')));
  await tester.pumpAndSettle();
}

/// A page of Settings in its sidebar, to tap: its icon, there while the sidebar is icons too.
Finder settingsNav(String page) =>
    find.descendant(of: find.byKey(Key('settings-nav-$page')), matching: find.byType(Icon)).first;

/// Whether the file tree's row for [path] is marked as the active tab's page (drawn as a
/// selected sidebar row).
bool treeRowSelected(WidgetTester tester, String path) =>
    tester.widget<FSidebarItem>(find.byKey(ValueKey('sidebar-file-$path'), skipOffstage: false)).selected;

/// The tab titles from left to right; a phone's (no strip: internal 1042) in the workspace's order.
List<String> tabTitles(WidgetTester tester) {
  if (find.byKey(const Key('tab-row')).evaluate().isEmpty) {
    return [for (final t in workspaceOf(tester).allTabs) t.destination.title];
  }
  final titles = find.byWidgetPredicate(
    (w) =>
        w is Text && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('tab-title-'),
  );
  final found = [for (final e in titles.evaluate()) (tester.getTopLeft(find.byWidget(e.widget)).dx, e.widget)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, w) in found) (w as Text).data!];
}

/// The title of the tab [index] (from the left), to tap or drag it.
Finder tabAt(WidgetTester tester, int index) =>
    find.byKey(ValueKey('tab-title-${workspaceOf(tester).tabs[index].id}'));

/// The page title at the end of the breadcrumb, in a canvas's bar on a phone, or (a phone's
/// note, its name large at its top: internal 1079) the page's.
/// The words a name field (`NameField`, or the words in its place) shows.
String nameShown(WidgetTester tester, Finder field) {
  final edit = find.descendant(of: field, matching: find.byType(EditableText));
  if (edit.evaluate().isNotEmpty) return tester.widget<EditableText>(edit).controller.text;
  return tester.widget<Text>(find.descendant(of: field, matching: find.byType(Text), matchRoot: true)).data!;
}

String pageTitle(WidgetTester tester) {
  final crumb = find.byKey(const Key('crumb-page'));
  if (crumb.evaluate().isNotEmpty) return nameShown(tester, crumb);
  final bar = find.descendant(of: find.byKey(const Key('phone-title')), matching: find.byType(Text));
  if (bar.evaluate().isNotEmpty) return tester.widget<Text>(bar.first).data!;
  return workspaceOf(tester).activeTab.destination.title;
}

/// Presses [key] with the modifiers asked for held down.
Future<void> press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool meta = false,
  bool shift = false,
  bool control = false,
}) async {
  final held = [
    if (meta) LogicalKeyboardKey.metaLeft,
    if (shift) LogicalKeyboardKey.shiftLeft,
    if (control) LogicalKeyboardKey.controlLeft,
  ];
  for (final k in held) {
    await tester.sendKeyDownEvent(k);
  }
  await tester.sendKeyEvent(key);
  for (final k in held.reversed) {
    await tester.sendKeyUpEvent(k);
  }
  await tester.pumpAndSettle();
}

/// Opens the inspector on [panel] (`outline`, `links`): the header's button, or on a phone ⋯'s
/// item (internal 1045).
Future<void> showInspector(WidgetTester tester, {String panel = 'outline'}) async {
  final button = find.byKey(const Key('toggle-inspector'));
  if (button.evaluate().isNotEmpty) {
    await tester.tap(button);
    await tester.pumpAndSettle();
    if (panel != 'outline') {
      await tester.tap(find.text(panel == 'links' ? 'Links' : panel));
      await tester.pumpAndSettle();
    }
    return;
  }
  await tester.tap(find.byKey(const Key('phone-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('more-menu-$panel')));
  await tester.pumpAndSettle();
}

/// Find in the page: the header's 🔍, or on a phone ⋯ › Find (a canvas's title menu: internal
/// 1047).
Future<void> openFind(WidgetTester tester) async {
  final button = find.byKey(const Key('open-quick-switcher'));
  if (button.evaluate().isNotEmpty) {
    await tester.tap(button);
  } else {
    final more = find.byKey(const Key('phone-more'));
    await tester.tap(more.evaluate().isNotEmpty ? more : find.byKey(const Key('phone-title')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more-menu-find')));
  }
  await tester.pumpAndSettle();
}
