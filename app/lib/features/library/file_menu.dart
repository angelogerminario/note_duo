import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../git_ui/version_history.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'add_files.dart';
import 'folder_look_panel.dart';
import 'library_operations.dart';
import 'new_items.dart';
import 'pins.dart';
import 'trash.dart';

/// A vault item's menu: a file tree row's (right click, or a hold on a touch screen), a phone's
/// note row and a folder page's ⋯. A folder: what can be made in it ([newItems]), Add Files/Photos, Scan a Document; a file: Open,
/// Open in New Tab, Version History; then where it is: Show in Finder, Copy Path, on a computer
/// Copy Full Path; then, writable, Pin, Rename, Move To, Icon and Color (a folder) or Duplicate
/// (a file), and Move to Trash. [pin]: the menu of a pin's own row, Unpin and moving it among
/// the pins in place of Pin. [sheet]: for a phone's sheet (`showMenuSheet`), what is done most (New or
/// Open, Pin, Rename, Move) in big buttons on top.
List<FItemGroupMixin> fileMenu(
  BuildContext context,
  WidgetRef ref,
  VaultItem item, {
  required bool canWrite,
  required bool pinned,
  VaultReveal? reveal,
  Bookmark? pin,
  bool sheet = false,
}) {
  final path = item.path;
  void open({bool newTab = false}) =>
      ref.read(workspaceProvider.notifier).open(Destination.open(path, item.kind), newTab: newTab);
  MenuAction button(IconData icon, String label, VoidCallback onPressed, {String? key}) =>
      MenuAction(key: key == null ? null : Key(key), icon: icon, title: label, onPress: onPressed);
  final folder = item.isFolder;
  void copy(String text) => unawaited(Clipboard.setData(ClipboardData(text: text)));
  // Where it is (internal 389, 1161): Show in Finder; Copy Path, from the vault's folder (as a
  // link writes it); on a computer, Copy Full Path on disk, where Show in Finder reaches.
  final place = FItemGroup(
    children: [
      if (reveal != null)
        button(
          FLucideIcons.folderSearch,
          reveal.label,
          () => unawaited(reveal.show(path, folder: folder)),
          key: 'menu-reveal',
        ),
      button(FLucideIcons.clipboardCopy, 'Copy Path', () => copy(path.value), key: 'menu-copy-path'),
      if (reveal != null && AppScrollBehavior.isDesktop)
        button(
          FLucideIcons.hardDrive,
          'Copy Full Path',
          () => copy(reveal.fullPath(path)),
          key: 'menu-copy-full-path',
        ),
    ],
  );
  final newHere = newItems(context, ref, path);
  // In a phone's sheet what is done most is a row of big buttons; the rest are its rows.
  final big = sheet && canWrite;
  final pins = canWrite ? _pinItems(ref, path, button, pinned, pin) : const <MenuAction>[];
  void rename() => showRenameDialog(context, ref, path);
  void move() => showMoveTo(context, ref, path);
  MenuButton large(MenuAction item) =>
      MenuButton(key: item.key, icon: item.icon!, title: item.title, onPress: item.onPress);
  return [
    if (big)
      FItemGroup(
        children: [
          MenuButtons(
            buttons: [
              folder
                  ? MenuButton(
                      key: const Key('menu-new'),
                      icon: AppIcons.add,
                      title: 'New',
                      submenu: [FItemGroup(children: newHere)],
                    )
                  : MenuButton(
                      key: const Key('menu-open'),
                      icon: pathIcon(context, path),
                      title: 'Open',
                      onPress: open,
                    ),
              large(pins.first),
              MenuButton(
                key: const Key('menu-rename'),
                icon: AppIcons.rename,
                title: 'Rename',
                onPress: rename,
              ),
              MenuButton(
                key: const Key('menu-move'),
                icon: AppIcons.moveTo,
                title: 'Move',
                onPress: move,
              ),
            ],
          ),
        ],
      )
    else if (folder && canWrite)
      FItemGroup(
        children: [
          MenuSubmenu(
            key: const Key('menu-new'),
            icon: AppIcons.add,
            title: 'New',
            submenu: [FItemGroup(children: newHere)],
          ),
        ],
      ),
    if (folder && canWrite) addFilesGroup(context, ref, path),
    if (!folder)
      FItemGroup(
        children: [
          if (!big) button(pathIcon(context, path), 'Open', open, key: 'menu-open'),
          if (offersTabs(context))
            openInNewTabItem(() => open(newTab: true), key: const Key('menu-open-new-tab')),
          if (ref.read(vaultSyncProvider) != null)
            button(
              AppIcons.history,
              'Version History',
              () => openVersionHistory(context, path.value),
              key: 'menu-history',
            ),
        ],
      ),
    place,
    if (canWrite) ...[
      FItemGroup(
        children: [
          ...big ? pins.skip(1) : pins,
          if (!big) ...[
            button(AppIcons.rename, 'Rename…', rename, key: 'menu-rename'),
            button(AppIcons.moveTo, 'Move To…', move, key: 'menu-move'),
          ],
          if (folder)
            button(
              AppIcons.color,
              'Icon and Color…',
              () => showFolderLook(context, ref, path),
              key: 'menu-folder-look',
            ),
          if (!folder)
            button(
              AppIcons.duplicate,
              'Duplicate',
              () => runFileAction(context, ref, (a) => a.duplicate(path)),
              key: 'menu-duplicate',
            ),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('menu-trash'),
            icon: AppIcons.delete,
            title: 'Move to Trash',
            destructive: true,
            onPress: () => moveToTrash(context, ref, path),
          ),
        ],
      ),
    ],
  ];
}

/// [fileMenu] for a note's row outside the files list ([RowMenus]).
List<FItemGroupMixin> noteRowMenu(BuildContext context, WidgetRef ref, VaultPath path) => fileMenu(
  context,
  ref,
  VaultItem(path, path.kind, modified: DateTime(0)),
  canWrite: ref.read(noteActionsProvider)?.canWrite ?? false,
  pinned: ref.read(pinsProvider).value?.isPinned(path) ?? false,
  reveal: ref.read(vaultRevealProvider),
  sheet: menusAreSheets(context),
);

/// Pin or Unpin; on a pin's own row, Unpin and moving it among the pins.
List<MenuAction> _pinItems(
  WidgetRef ref,
  VaultPath path,
  MenuAction Function(IconData, String, VoidCallback, {String? key}) button,
  bool pinned,
  Bookmark? pin,
) {
  final pins = ref.read(pinsProvider.notifier);
  if (pin == null) {
    return [
      pinned
          ? button(AppIcons.unpin, 'Unpin', () => pins.toggle(path), key: 'menu-pin')
          : button(AppIcons.pin, 'Pin', () => pins.toggle(path), key: 'menu-pin'),
    ];
  }
  final all = ref.read(pinsProvider).value?.items ?? const <Bookmark>[];
  final at = all.indexWhere((b) => b.id == pin.id);
  return [
    button(AppIcons.unpin, 'Unpin', () => pins.remove(pin.id), key: 'menu-unpin'),
    if (at > 0) button(FLucideIcons.arrowUp, 'Move Up', () => pins.shift(pin.id, -1), key: 'menu-pin-up'),
    if (at >= 0 && at < all.length - 1)
      button(FLucideIcons.arrowDown, 'Move Down', () => pins.shift(pin.id, 1), key: 'menu-pin-down'),
  ];
}
