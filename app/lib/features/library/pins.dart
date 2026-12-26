import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../services/services.dart';
import 'file_tree.dart';
import 'library_state.dart';

/// The open vault's pinned files and folders ("Pinned" in the sidebar), kept in
/// `.noteduo/bookmarks.json` so they travel with the vault. Pins follow renames and moves; trashing
/// an item from the library unpins it. Only a writable vault changes them: a picked folder shows
/// the pins it holds, if any, and never gets a `.noteduo` folder.
final pinsProvider = AsyncNotifierProvider<Pins, BookmarkList>(Pins.new);

class Pins extends AsyncNotifier<BookmarkList> {
  KeptSave? _saves;

  @override
  Future<BookmarkList> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return const BookmarkList();
    final follow = session.vault.changes.listen(_follow);
    ref.onDispose(() => unawaited(follow.cancel()));
    final saves = KeptSave(session.documents, ref.read(saveProblemsProvider.notifier), 'the pins');
    _saves = saves;
    ref.onDispose(saves.stop);
    try {
      final json = await session.vault.readMetadata(BookmarkList.fileName);
      return json is Map<String, Object?> ? BookmarkList.fromJson(json) : const BookmarkList();
    } on Object {
      return const BookmarkList(); // unreadable: none
    }
  }

  void _follow(VaultChange change) {
    if (change case VaultMoved(:final from, :final to)) {
      if (state.value?.following(from, to) case final next?) unawaited(_set(next));
    }
  }

  /// Pins [path] at the end, or unpins it.
  Future<void> toggle(VaultPath path) async {
    if (state.value case final list?) await _set(list.toggled(path, id: _newId()));
  }

  Future<void> remove(String id) async {
    if (state.value case final list?) await _set(list.without(id));
  }

  /// Moves the pin [id] [by] places (−1: up).
  Future<void> shift(String id, int by) async {
    final list = state.value;
    if (list == null) return;
    final from = list.items.indexWhere((b) => b.id == id);
    final to = from + by;
    if (from < 0 || to < 0 || to >= list.items.length) return;
    await _set(list.reordered(from, to));
  }

  /// [path] went to the trash: its pins, and those of what was inside it, go.
  Future<void> dropTrashed(VaultPath path) async {
    if (state.value?.dropping(path) case final next?) await _set(next);
  }

  /// [path] came back from the trash, to [to]: the pins it had in [before] too.
  Future<void> putBack(BookmarkList before, VaultPath path, VaultPath to) async {
    if (state.value?.restoring(before, path, to) case final next?) await _set(next);
  }

  Future<void> _set(BookmarkList next) async {
    final session = ref.read(openVaultProvider).value;
    if (session == null || session.readOnly) return;
    state = AsyncData(next);
    await _saves?.save(() => session.vault.writeMetadata(BookmarkList.fileName, next.toJson()));
  }

  static final _random = Random.secure();

  /// A random UUID (version 4), as pin ids are.
  static String _newId() {
    final b = [for (var i = 0; i < 16; i++) _random.nextInt(256)];
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join().toUpperCase();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

/// A row of the Pinned section: a pin (with the pin), or an item inside a pinned folder
/// that is open.
typedef PinnedRow = ({TreeRow row, Bookmark? pin});

/// The Pinned section's rows, in the pins' order: each pin as its item in the tree (a pin to a
/// missing item still shows), and the inside of a pinned folder that is open (folders open and
/// close as in the file tree); null until listed.
final pinnedRowsProvider = Provider.autoDispose<List<PinnedRow>?>((ref) {
  final pins = ref.watch(pinsProvider).value;
  final items = ref.watch(vaultItemsProvider).value;
  final expanded = ref.watch(expandedFoldersProvider);
  if (pins == null || items == null) return null;
  final byPath = <VaultPath, FileNode>{};
  void index(List<FileNode> nodes) {
    for (final n in nodes) {
      byPath[n.path] = n;
      index(n.children);
    }
  }

  index(buildFileTree(items));
  final rows = <PinnedRow>[];
  final count = pins.items.length;
  for (final (i, pin) in pins.items.indexed) {
    final node =
        byPath[pin.path] ??
        FileNode(VaultItem(pin.path, pin.path.kind, modified: DateTime.fromMillisecondsSinceEpoch(0)));
    rows.add((row: (node: node, depth: [(i, count)]), pin: pin));
    if (node.isFolder && expanded.contains(node.path)) {
      for (final r in visibleRows(node.children, expanded.contains)) {
        rows.add((row: (node: r.node, depth: [(i, count), ...r.depth]), pin: null));
      }
    }
  }
  return rows;
});
