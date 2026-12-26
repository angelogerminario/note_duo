// The Mac's menu bar (internal 51): Flutter's PlatformMenuBar replaces the whole bar, so the
// app, Edit and Window menus are rebuilt around the screen's own, in the Mac's order.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/app_keys.dart';
import 'package:note_duo/shell/format_menu.dart';
import 'package:note_duo/shell/mac_menu_bar.dart';

List<String> _labels(List<PlatformMenuItem> items) => [for (final item in items) item.label];

Iterable<PlatformMenuItem> _flat(PlatformMenuItem item) =>
    item is PlatformMenuItemGroup ? item.members.expand(_flat) : [item];

void main() {
  test('the app menu, File, Edit, View, Window; Settings… is ⌘,', () {
    var opened = 0;
    const file = [PlatformMenuItem(label: 'New Note')];
    const view = [PlatformMenuItem(label: 'Toggle Sidebar')];
    final menus = macMenus(onSettings: () => opened++, file: file, view: view);
    expect(_labels(menus), ['Note Duo', 'File', 'Edit', 'View', 'Window']);

    final app = (menus.first as PlatformMenu).menus;
    final provided = [
      for (final group in app.whereType<PlatformMenuItemGroup>())
        for (final item in group.members.whereType<PlatformProvidedMenuItem>()) item.type,
    ];
    expect(provided.first, PlatformProvidedMenuItemType.about);
    expect(provided.last, PlatformProvidedMenuItemType.quit);
    final settings = (app[1] as PlatformMenuItemGroup).members.single;
    expect(settings.label, 'Settings…');
    expect(settings.shortcut, AppKeys.settings);
    settings.onSelected!();
    expect(opened, 1);

    final edit = [
      for (final group in (menus[2] as PlatformMenu).menus.cast<PlatformMenuItemGroup>()) ...group.members,
    ];
    expect(_labels(edit), ['Undo', 'Redo', 'Cut', 'Copy', 'Paste', 'Select All']);
    expect(edit[3].shortcut, const SingleActivator(LogicalKeyboardKey.keyC, meta: true));
  });

  test('Go comes after View, before Window', () {
    const go = [PlatformMenuItem(label: 'Back')];
    expect(_labels(macMenus(onSettings: () {}, view: go, go: go)), [
      'Note Duo',
      'Edit',
      'View',
      'Go',
      'Window',
    ]);
    expect((AppKeys.tab(1).trigger, AppKeys.tab(1).meta), (LogicalKeyboardKey.digit1, true));
    expect((AppKeys.tab(9).trigger, AppKeys.tab(9).meta), (LogicalKeyboardKey.digit9, true));
  });

  test('the iPad: the system menus with ours in them, then Go; Tab shortcuts left out', () {
    var opened = 0;
    final go = [
      PlatformMenuItemGroup(
        members: [
          PlatformMenuItem(label: 'Back', shortcut: AppKeys.back, onSelected: () {}),
          PlatformMenuItem(label: 'Next Tab', shortcut: AppKeys.nextTab, onSelected: () => opened++),
        ],
      ),
    ];
    final menus = iPadMenus(
      onSettings: () {},
      file: const [PlatformMenuItem(label: 'New Note')],
      go: go,
    );
    expect(_labels(menus), ['App Info', 'File', 'Edit', 'View', 'Go']);
    expect((menus[0] as PlatformMenu).menus.expand(_flat).map((i) => i.label), contains('Settings…'));
    expect((menus[1] as PlatformMenu).menus.single.label, 'New Note');
    final edit = (menus[2] as PlatformMenu).menus.expand(_flat).toList();
    expect(edit.firstWhere((i) => i.onSelectedIntent is UndoTextIntent).label, isNotEmpty);
    final items = (menus.last as PlatformMenu).menus.expand(_flat).toList();
    expect(items.first.shortcut, AppKeys.back, reason: 'a named key stays');
    expect(items.last.shortcut, isNull, reason: 'Tab: left out of the menu');
    items.last.onSelected!();
    expect(opened, 1);
  });

  test('on the iPad no key is in a menu twice, nor one UIKit can’t name: either ends the app', () {
    final menus = iPadMenus(
      onSettings: () {},
      file: const [
        PlatformMenuItem(label: 'Paste too', shortcut: SingleActivator(LogicalKeyboardKey.keyV, meta: true)),
      ],
      format: formatMenu(null, 0),
      go: const [
        PlatformMenuItem(label: 'Go', shortcut: SingleActivator(LogicalKeyboardKey.keyB, meta: true)),
      ],
    );
    Iterable<PlatformMenuItem> all(PlatformMenuItem item) => switch (item) {
      PlatformMenuItemGroup(:final members) => members.expand(all),
      PlatformMenu(:final menus) => menus.expand(all),
      _ => [item],
    };
    // The package's own Edit has keys of its own (⌘E); in two menus of the bar they are harmless.
    for (final menu in menus) {
      final keys = [
        for (final item in all(menu))
          if (item.shortcut case final SingleActivator s) s,
      ];
      expect(keys.where((k) => k.trigger.keyLabel.length != 1), isEmpty, reason: menu.label);
      final names = [
        for (final k in keys) '${k.trigger.keyLabel} ${k.shift} ${k.alt} ${k.control} ${k.meta}',
      ];
      expect(names.toSet().length, names.length, reason: '${menu.label}: $names');
    }
    expect(menus.expand(all).firstWhere((i) => i.label == 'Paste too').shortcut, isNull);
  });

  testWidgets('a phone has no menu bar', (t) async {
    final before = t.binding.platformMenuDelegate;
    installTabletMenus();
    expect(t.binding.platformMenuDelegate, same(before));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('a screen without its own menus has the app menu, Edit and Window', () {
    expect(_labels(macMenus(onSettings: () {})), ['Note Duo', 'Edit', 'Window']);
  });
}
