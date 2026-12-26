import 'dart:typed_data';

import 'file_names.dart';
import 'vault.dart';
import 'vault_path.dart';
import 'vault_types.dart';

/// A file brought in from outside the vault: its path relative to what was dropped
/// (`photo.png`, or `Trip/a.md` for a dropped folder `Trip`) and its bytes.
typedef ImportedFile = ({String relativePath, Uint8List bytes});

extension VaultImport on Vault {
  /// Copies [files] into [folder] (drops on the file tree), keeping dropped folders:
  /// - every name is cleaned ([cleanFileName], extensions kept); a name that collides gets a
  ///   number (`photo 1.png`), and so does a dropped folder whose name is taken (`Trip 1/`,
  ///   once for all its files) — nothing in the vault is replaced
  /// - hidden files and folders (`.DS_Store`, `.git/`) are skipped: junk in a vault
  ///
  /// The paths created, in order. Throws on the first failure (what was copied stays).
  Future<List<VaultPath>> importFiles(List<ImportedFile> files, VaultPath folder) async {
    final created = <VaultPath>[];
    final renamedRoots = <String, String>{};
    for (final file in files) {
      final parts = [
        for (final p in file.relativePath.replaceAll(r'\', '/').split('/'))
          if (cleanFileName(p, keepExtension: true) case final clean when clean.isNotEmpty) nfc(clean),
      ];
      if (parts.isEmpty || parts.any((p) => p.startsWith('.'))) continue;
      final fileName = parts.removeLast();
      var parent = folder;
      if (parts.isNotEmpty) {
        final root = parts.first;
        var rootName = renamedRoots[root];
        if (rootName == null) {
          final desired = _child(folder, root);
          rootName = await exists(desired) ? (await uniquePath(desired)).name : root;
          renamedRoots[root] = rootName;
        }
        parts[0] = rootName;
        for (final part in parts) {
          parent = _child(parent, part);
        }
        await createFolder(parent);
      }
      final target = await uniquePath(_child(parent, fileName));
      await create(target, file.bytes);
      created.add(target);
    }
    return created;
  }

  static VaultPath _child(VaultPath folder, String name) =>
      folder.child(name) ?? (throw VaultInvalidName(name));
}
