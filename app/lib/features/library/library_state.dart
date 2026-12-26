import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../planner_data/planner_data.dart' show isPlannerPath, showPlannerFilesPreference;
import '../../services/services.dart';
import 'file_tree.dart';

/// The folders open in the file tree, for the open vault (none when another vault opens).
/// A folder renamed or moved stays open; one trashed is forgotten.
final expandedFoldersProvider = NotifierProvider<ExpandedFolders, Set<VaultPath>>(ExpandedFolders.new);

class ExpandedFolders extends Notifier<Set<VaultPath>> {
  @override
  Set<VaultPath> build() {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session != null) {
      final follow = session.vault.changes.listen(_follow);
      ref.onDispose(() => unawaited(follow.cancel()));
    }
    return const {};
  }

  void _follow(VaultChange change) {
    switch (change) {
      case VaultMoved(:final from, :final to) when state.any((p) => p.isWithin(from)):
        state = {for (final p in state) movedPath(p, from, to)};
      case VaultDeleted(:final path) when state.contains(path):
        state = {...state}..remove(path);
      default:
    }
  }

  bool isExpanded(VaultPath folder) => state.contains(folder);

  void toggle(VaultPath folder) => setExpanded(folder, !state.contains(folder));

  void setExpanded(VaultPath folder, bool expanded) {
    if (expanded == state.contains(folder)) return;
    state = expanded ? {...state, folder} : ({...state}..remove(folder));
  }

  /// Opens [path]'s folders, so its row shows.
  void reveal(VaultPath path) {
    final folders = <VaultPath>[];
    for (var p = path.parent; p != null && !p.isRoot; p = p.parent) {
      folders.add(p);
    }
    if (folders.every(state.contains)) return;
    state = {...state, ...folders};
  }
}

/// The page's file whose row the sidebar's tree should bring into view; null once it has.
///
/// The tree follows the page (`follow`): a file opened anywhere opens its folders there and shows
/// its row. Only a change of page does it, so a folder closed over the open
/// note stays closed, and a note renamed or moved opens nothing. A file opened from the list
/// itself (`picked`) doesn't scroll it, and a touch of the list ends the wait (`done`).
final treeRevealProvider = NotifierProvider<TreeReveal, VaultPath?>(TreeReveal.new);

class TreeReveal extends Notifier<VaultPath?> {
  VaultPath? _page, _picked;

  @override
  VaultPath? build() {
    _page = _picked = null;
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session != null) {
      final moves = session.vault.changes.listen((change) {
        if (change case VaultMoved(:final from, :final to)) {
          if (_page case final page? when page.isWithin(from)) _page = movedPath(page, from, to);
          if (state case final row? when row.isWithin(from)) state = movedPath(row, from, to);
        }
      });
      ref.onDispose(() => unawaited(moves.cancel()));
    }
    return null;
  }

  /// [page] is the one open now (null: no file's).
  void follow(VaultPath? page) {
    final picked = _picked;
    _picked = null;
    if (page == _page) return;
    _page = page;
    state = page == picked ? null : page;
    if (page != null) ref.read(expandedFoldersProvider.notifier).reveal(page);
  }

  /// [path] was opened from a row of the list, where the user is looking.
  void picked(VaultPath path) => _picked = path;

  void done() => state = null;
}

/// The text in the search field of a phone's Home.
final libraryFilterProvider = NotifierProvider<LibraryFilter, String>(LibraryFilter.new);

class LibraryFilter extends Notifier<String> {
  @override
  String build() {
    ref.watch(openVaultProvider.select((s) => s.value?.record.id));
    return '';
  }

  void set(String text) => state = text;
}

/// The open vault's file tree; null until listed. The calendar's folder and the to-do lists'
/// note are left out unless Settings shows them (internal 1009): the Calendar and To-do screens
/// are theirs.
final fileTreeProvider = Provider.autoDispose<List<FileNode>?>((ref) {
  final items = ref.watch(vaultItemsProvider).value;
  final all = ref.watch(showPlannerFilesPreference.provider);
  if (items == null) return null;
  return buildFileTree(all ? items : items.where((i) => !isPlannerPath(i.path)));
});

/// The folder a drag over the tree would drop into (its row is highlighted; the vault's root
/// highlights the Files header). A closed folder held over for a moment opens.
final libraryDropTargetProvider = NotifierProvider.autoDispose<LibraryDropTarget, VaultPath?>(
  LibraryDropTarget.new,
);

class LibraryDropTarget extends Notifier<VaultPath?> {
  Timer? _spring;

  /// How long a drag waits over a closed folder before it opens.
  static const springDelay = Duration(milliseconds: 800);

  @override
  VaultPath? build() {
    ref.onDispose(() => _spring?.cancel());
    return null;
  }

  void enter(VaultPath folder) {
    if (state == folder) return;
    state = folder;
    _spring?.cancel();
    final expanded = ref.read(expandedFoldersProvider.notifier);
    if (folder.isRoot || expanded.isExpanded(folder)) return;
    _spring = Timer(springDelay, () {
      if (ref.mounted && state == folder) expanded.setExpanded(folder, true);
    });
  }

  void leave(VaultPath folder) {
    if (state != folder) return;
    _spring?.cancel();
    state = null;
  }
}
