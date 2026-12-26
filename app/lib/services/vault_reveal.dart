import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../platform/file_reveal.dart';
import 'open_vault.dart';
import 'vault_session.dart';

/// "Show in Finder" for the open vault's files (internal 389); null while no vault is open,
/// where the platform has no file manager to show, and in an encrypted local vault: its files
/// are git-crypt's ciphertext on disk (a git vault's are plain on the device). Follows
/// encryption turned on or off while the vault is open.
final vaultRevealProvider = Provider.autoDispose<VaultReveal?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final reveal = ref.watch(fileRevealProvider);
  if (session == null || reveal == null) return null;
  if (session.encryption case final encryption?) {
    final on = encryption.isOn;
    void changed() {
      if (encryption.isOn != on) ref.invalidateSelf();
    }

    encryption.state.addListener(changed);
    ref.onDispose(() => encryption.state.removeListener(changed));
    if (on) return null;
  }
  return VaultReveal(session, reveal);
});

final class VaultReveal {
  const VaultReveal(this.session, this._reveal);

  final VaultSession session;
  final FileReveal _reveal;

  /// "Show in Finder", "Show in Files".
  String get label => 'Show in ${_reveal.place}';

  /// The file manager's name.
  String get place => _reveal.place;

  /// Shows [path] in the file manager. Whether it went.
  Future<bool> show(VaultPath path, {required bool folder}) async {
    if ((session.encryption?.isOn ?? false) || session.isClosed) return false;
    return _reveal.reveal(fullPath(path), folder: folder);
  }

  /// [path] on disk: the vault's folder and the path in it (Copy Full Path, internal 1161), as
  /// the system writes paths.
  String fullPath(VaultPath path) {
    final root = session.root.endsWith('/') ? session.root : '${session.root}/';
    return nativePath(path.value.isEmpty ? root : '$root${path.value}', windows: Platform.isWindows);
  }
}
