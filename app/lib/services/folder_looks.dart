import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import 'open_vault.dart';
import 'settled_changes.dart';

/// The open vault's folder looks (an icon and a colour kept in a hidden file in each customized
/// folder), by folder. Read again shortly after a look changes (here, in another app or through sync)
/// or folders come, go or move.
final folderLooksProvider = FutureProvider.autoDispose<Map<VaultPath, FolderLook>>((ref) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return const {};
  bool matters(VaultChange c) => switch (c) {
    VaultModified(:final path) => FolderLook.isFile(path),
    _ => true,
  };
  onSettledChanges(ref, session.vault.changes.where(matters), ref.invalidateSelf);
  return session.vault.folderLooks();
}, retry: (_, _) => null);
