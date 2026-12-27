import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/folder_access.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show withSlashes;

/// App folders under a new temporary folder, deleted after the test. Mock files only: tests
/// never open a real vault.
Future<AppDirectories> tempDirectories() async {
  final root = await Directory.systemTemp.createTemp('note-duo-app-');
  addTearDown(() => _delete(root));
  final dirs = AppDirectories.under(root.path);
  await dirs.ensure();
  return dirs;
}

/// Tried again for two seconds: Windows refuses to delete a file that is still being let go, and on a busy
/// computer something the app wrote last may land while its folder is being deleted.
Future<void> _delete(Directory folder) async {
  for (var left = 40; ; left--) {
    try {
      await folder.delete(recursive: true);
      return;
    } on FileSystemException {
      if (left == 0) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}

/// A folder "picked in Files": a temporary folder outside the app's ones.
Future<String> tempFolder(String name, Map<String, String> files) async {
  final parent = await Directory.systemTemp.createTemp('note-duo-picked-');
  addTearDown(() => _delete(parent));
  final root = '${parent.path}/$name';
  for (final MapEntry(:key, :value) in files.entries) {
    await (File('$root/$key')..parent.createSync(recursive: true)).writeAsString(value);
  }
  await Directory(root).create(recursive: true);
  return root;
}

/// The folder picker and bookmarks, faked: a bookmark is `bm:<path>` (`bm2:` once refreshed).
final class FakeFolderAccess implements FolderAccess {
  /// What the next pick returns; null: the user cancels.
  String? nextPick;

  /// What a pick's bookmark starts with: another one makes a new bookmark for the same folder.
  String mark = 'bm';

  /// Bookmarks that don't resolve any more, whatever is at their path.
  final dead = <String>{};

  /// Bookmarks whose folder was moved: where it is now.
  final moved = <String, String>{};

  /// Bookmarks resolve as stale and come back refreshed.
  bool stale = false;

  /// Paths whose bookmark no longer resolves.
  final unreachable = <String>{};
  final opened = <String>[];
  final released = <String>[];

  @override
  bool get canPick => true;

  @override
  Future<PickedFolder?> pick() async {
    final path = nextPick;
    if (path == null) return null;
    return PickedFolder(path: path, name: path.split('/').last, bookmark: '$mark:$path');
  }

  @override
  Future<FolderGrant> open(String bookmark) async {
    final path = moved[bookmark] ?? bookmark.substring(bookmark.indexOf(':') + 1);
    if (dead.contains(bookmark) || unreachable.contains(path)) {
      throw const FolderUnavailable('The folder can’t be reached.');
    }
    opened.add(path);
    return FolderGrant(
      path: path,
      freshBookmark: stale ? 'bm2:$path' : null,
      release: () async => released.add(path),
    );
  }
}

/// A container with the app's real providers on [dirs] and [folders].
ProviderContainer appContainer(AppDirectories dirs, FolderAccess folders) => ProviderContainer(
  overrides: [
    appDirectoriesProvider.overrideWith((ref) async => dirs),
    folderAccessProvider.overrideWithValue(folders),
  ],
);

/// Files under [root], relative, sorted.
Future<List<String>> filesUnder(String root) async => [
  await for (final e in Directory(root).list(recursive: true))
    if (e is File) withSlashes(e.path.substring(root.length + 1), windows: Platform.isWindows),
]..sort();
