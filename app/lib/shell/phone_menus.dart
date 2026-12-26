import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../features/files/file_actions.dart';
import '../features/library/library.dart';
import '../git_ui/version_history.dart';
import '../platform/file_views.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'edited_text.dart';
import 'note_mode_button.dart';
import 'page_kind.dart';
import 'shell_inspector.dart';
import 'shell_state.dart';
import 'trash_shown.dart';

// A phone's page menu (internal 1187): ⋯ at a page's top, one menu in one order on every type:
// where the file lives (its folder, when it was edited) · big buttons for what it is opened for
// most (Find, Outline, Links, Share) · how a note shows · the file (Rename, Move To, Pin) and
// More, with the rest · Move to Trash. What a page has buttons for itself isn't here: a PDF and a picture
// have no big ones, a picture no Move to Trash. No tabs, no forward, no Home (internal 1183, 1178); the
// title is never a menu.

/// The phone's ⋯ menu for [tab]'s page; [origin] (global) is ⋯, where an iPad's share sheet
/// points.
List<FItemGroupMixin> pageMenu(BuildContext context, WidgetRef ref, WorkspaceTab tab, Rect origin) {
  final destination = tab.destination;
  final path = destination.path;
  final session = ref.read(openVaultProvider).value;
  if (session == null) return const [];
  final canWrite = !session.readOnly;
  final note = destination is NoteDestination;
  final buttons = _buttons(context, ref, destination, origin);
  final newNoteItem = MenuAction(
    key: const Key('more-menu-new-note'),
    icon: AppIcons.note,
    title: 'New Note',
    onPress: () => unawaited(newNote(context, ref, folder: path?.parent)),
  );
  if (path == null) {
    return [
      if (canWrite) FItemGroup(children: [newNoteItem]),
      if (destination is TrashDestination) ...emptyTrashItems(context, ref),
    ];
  }
  final more = [
    ..._moreItems(context, ref, destination, path, canWrite: canWrite),
    if (canWrite) newNoteItem,
  ];
  return [
    _whereGroup(ref, session, path),
    if (buttons.isNotEmpty) FItemGroup(children: [MenuButtons(buttons: buttons)]),
    if (note) FItemGroup(children: [noteModeChoices(ref, path)]),
    // What the page adds (a canvas's settings: internal 1201), where a note has its modes.
    ...ref.read(pageMenuProvider(tab.current.id)).itemsFor(context),
    if (canWrite || more.isNotEmpty)
      FItemGroup(
        children: [
          if (canWrite) ..._fileItems(context, ref, path),
          if (more.isNotEmpty)
            MenuSubmenu(
              key: const Key('more-menu-more'),
              icon: AppIcons.more,
              title: 'More',
              submenu: [FItemGroup(children: more)],
            ),
        ],
      ),
    if (canWrite && PageKind.of(destination) != PageKind.picture)
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('title-menu-trash'),
            icon: AppIcons.delete,
            title: 'Move to Trash',
            destructive: true,
            onPress: () => unawaited(_trashPage(context, ref, tab, path)),
          ),
        ],
      ),
  ];
}

/// Trashes the page's file and leaves the page, as ‹ does; Undo opens it again.
Future<void> _trashPage(BuildContext context, WidgetRef ref, WorkspaceTab tab, VaultPath path) async {
  final workspace = ref.read(workspaceProvider.notifier);
  final gone = await trashShown(context, ref, path);
  if (gone) workspace.goBack(1, tab.id);
}

/// The big buttons: Find (a note, a canvas), a note's Outline and Links, Share; none
/// for a PDF and a picture, whose pages have their own.
List<MenuButton> _buttons(BuildContext context, WidgetRef ref, Destination destination, Rect origin) {
  void inspector(InspectorTab panel) {
    ref.read(inspectorTabProvider.notifier).choose(panel);
    ref.read(shellProvider.notifier).setInspectorShown(true);
  }

  final path = destination.path, views = ref.read(fileViewsProvider);
  if (_hasOwnButtons(destination)) return const [];
  return [
    if (PageKind.of(destination).finds)
      MenuButton(
        key: const Key('more-menu-find'),
        icon: AppIcons.search,
        title: 'Find',
        onPress: () => findInPage(context, ref),
      ),
    if (destination is NoteDestination) ...[
      MenuButton(
        key: const Key('more-menu-outline'),
        icon: FLucideIcons.listTree,
        title: 'Outline',
        onPress: () => inspector(InspectorTab.outline),
      ),
      MenuButton(
        key: const Key('more-menu-links'),
        icon: AppIcons.link,
        title: 'Links',
        onPress: () => inspector(InspectorTab.links),
      ),
    ],
    if (path != null && views.canShare)
      MenuButton(
        key: const Key('title-menu-share'),
        icon: AppIcons.share,
        title: 'Share',
        onPress: () => unawaited(shareFile(context, ref, path, origin)),
      ),
  ];
}

bool _hasOwnButtons(Destination destination) => switch (PageKind.of(destination)) {
  PageKind.pdf || PageKind.picture => true,
  _ => false,
};

/// The menu's first row: the file's folder (a tap shows it) and when it was edited.
FItemGroupMixin _whereGroup(WidgetRef ref, VaultSession session, VaultPath path) {
  final folders = [for (var p = path.parent; p != null && !p.isRoot; p = p.parent) p.name].reversed;
  final edited = ref.read(noteEditedProvider(path)).value;
  return FItemGroup(
    children: [
      MenuAction(
        key: const Key('title-menu-folder'),
        icon: AppIcons.folder,
        title: [session.record.name, ...folders].join(' › '),
        subtitle: edited == null ? null : 'Edited ${relativeTime(edited, DateTime.now())}',
        onPress: () => showInSidebar(ref, path),
      ),
    ],
  );
}

/// What is done to the file most.
List<MenuAction> _fileItems(BuildContext context, WidgetRef ref, VaultPath path) {
  final pinned = ref.read(pinsProvider).value?.isPinned(path) ?? false;
  final pins = ref.read(pinsProvider.notifier);
  return [
    MenuAction(
      key: const Key('title-menu-pin'),
      icon: pinned ? AppIcons.unpin : AppIcons.pin,
      title: pinned ? 'Unpin' : 'Pin',
      onPress: () => unawaited(pins.toggle(path)),
    ),
    MenuAction(
      key: const Key('title-menu-rename'),
      icon: AppIcons.rename,
      title: 'Rename…',
      onPress: () => showRenameDialog(context, ref, path),
    ),
    MenuAction(
      key: const Key('title-menu-move'),
      icon: AppIcons.moveTo,
      title: 'Move To…',
      onPress: () => showMoveTo(context, ref, path),
    ),
  ];
}

/// The rest of what can be done to the file, under More.
List<MenuAction> _moreItems(
  BuildContext context,
  WidgetRef ref,
  Destination destination,
  VaultPath path, {
  required bool canWrite,
}) {
  return [
    if (canWrite)
      MenuAction(
        key: const Key('title-menu-duplicate'),
        icon: AppIcons.duplicate,
        title: 'Duplicate',
        onPress: () => unawaited(runFileAction(context, ref, (a) => a.duplicate(path))),
      ),
    if (ref.read(vaultSyncProvider) != null)
      MenuAction(
        key: const Key('title-menu-history'),
        icon: AppIcons.history,
        title: 'Version History',
        onPress: () => openVersionHistory(context, path.value),
      ),
  ];
}

/// Shows [path] in the sidebar: its folders opened in the tree, the search field emptied, the
/// sidebar over the page; on a phone Home is the sidebar's page (internal 1179): it goes there.
void showInSidebar(WidgetRef ref, VaultPath path) {
  ref.read(libraryFilterProvider.notifier).set('');
  ref.read(expandedFoldersProvider.notifier).reveal(path);
  if (ref.read(phoneHistoryProvider)) {
    ref.read(workspaceProvider.notifier).goHome();
  } else {
    ref.read(shellProvider.notifier).setSidebarShown(true);
  }
}
