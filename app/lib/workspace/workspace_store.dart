import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart' show listedName;

import '../services/services.dart';

/// Where each vault's tabs are kept between launches: on the device, never in the vault.
abstract interface class WorkspaceStore {
  /// The saved workspace JSON of vault [vaultId], or null (none saved, unreadable).
  Future<Object?> load(String vaultId);

  Future<void> save(String vaultId, Map<String, Object?> json);

  /// Drops what is kept for vaults whose id isn't in [keep] (removed from the list).
  Future<void> removeOthers(Iterable<String> keep);
}

/// `workspaces/<vault id>.json` in Application Support. Writes are atomic (temp + rename);
/// an unreadable file counts as none (the tabs start on Home).
final class FileWorkspaceStore implements WorkspaceStore {
  FileWorkspaceStore(this.folder);

  final String folder;

  String _path(String vaultId) => '$folder/$vaultId.json';

  @override
  Future<Object?> load(String vaultId) async {
    final file = File(_path(vaultId));
    try {
      return jsonDecode(await file.readAsString());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(String vaultId, Map<String, Object?> json) async {
    await writeFileAtomically(_path(vaultId), jsonEncode(json));
  }

  @override
  Future<void> removeOthers(Iterable<String> keep) async {
    final kept = keep.toSet();
    final dir = Directory(folder);
    if (!await dir.exists()) return;
    await for (final entry in dir.list()) {
      final name = listedName(entry.path, windows: Platform.isWindows);
      if (!kept.contains(name.split('.').first)) {
        await entry.delete();
      }
    }
  }
}

/// In memory (widget tests).
final class MemoryWorkspaceStore implements WorkspaceStore {
  final saved = <String, Map<String, Object?>>{};
  int saves = 0;

  @override
  Future<Object?> load(String vaultId) async => saved[vaultId];

  @override
  Future<void> save(String vaultId, Map<String, Object?> json) async {
    saved[vaultId] = json;
    saves++;
  }

  @override
  Future<void> removeOthers(Iterable<String> keep) async {
    final kept = keep.toSet();
    saved.removeWhere((id, _) => !kept.contains(id));
  }
}

/// The workspaces' folder; widget tests override it with a [MemoryWorkspaceStore].
final workspaceStoreProvider = FutureProvider<WorkspaceStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return FileWorkspaceStore('${dirs.support}/workspaces');
});
