// iOS Data Protection while the open vault is encrypted (ENCRYPTION.md "Locked iPhones and iPads"): `completeUnlessOpen`
// on the vault folder (`.git` aside) and on its index, so neither can be read while the
// phone is locked; back to the system default when encryption is turned off. A plain vault
// is never touched, nor the files of a picked folder (other apps use them).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../platform/file_protection.dart';
import 'git/vault_sync.dart';
import 'local_encryption.dart';
import 'open_vault.dart';
import 'vault_record.dart';
import 'vault_session.dart';

/// Whether the open vault is encrypted: a local vault's files (while they convert too), or a
/// git vault's repository.
final vaultEncryptedProvider = Provider<bool>((ref) {
  final session = ref.watch(openVaultProvider.select((v) => v.value));
  if (session == null) return false;
  if (ref.watch(vaultSyncProvider) != null) {
    return ref.watch(syncStateProvider.select((s) => s.value?.isEncrypted ?? false));
  }
  final local = session.encryption;
  if (local == null) return false;
  void changed() => ref.invalidateSelf();
  local.state.addListener(changed);
  ref.onDispose(() => local.state.removeListener(changed));
  return local.state.value.phase != LocalEncryptionPhase.off;
});

/// Whether Data Protection holds on the open vault: false while it's encrypted and its folder
/// refused it (a provider's folder) or isn't ours to change (a picked folder). The gate keeps
/// it alive while a vault is open.
final vaultProtectionProvider = NotifierProvider<VaultProtection, bool>(VaultProtection.new);

class VaultProtection extends Notifier<bool> {
  VaultSession? _session;

  /// What was last applied to [_session]'s files (null: nothing yet).
  bool? _on;
  Future<void> _tail = Future.value();
  StreamSubscription<VaultChange>? _changes;

  @override
  bool build() {
    final session = ref.watch(openVaultProvider.select((v) => v.value));
    final encrypted = ref.watch(vaultEncryptedProvider);
    if (!identical(session, _session)) {
      _session = session;
      _on = null;
    }
    unawaited(_changes?.cancel());
    _changes = null;
    // A file that comes later (a sync, another app) may not take its folder's class.
    if (session != null && encrypted && session.record.kind != VaultKind.folder) {
      _changes = session.vault.changes.listen((change) => _came(session, change));
    }
    ref.onDispose(() => unawaited(_changes?.cancel()));
    // A plain vault is left alone unless it was protected in this session (turned off).
    if (session != null && (encrypted || _on == true) && _on != encrypted) {
      _on = encrypted;
      _tail = _tail.then((_) => _apply(session, on: encrypted)).catchError((Object _) {});
    }
    return true;
  }

  void _came(VaultSession session, VaultChange change) {
    final protection = ref.read(fileProtectionProvider);
    if (!protection.isSupported) return;
    const level = ProtectionClass.completeUnlessOpen;
    final path = switch (change) {
      VaultCreated(:final path) || VaultModified(:final path) || VaultMoved(to: final path) => path,
      VaultRescanNeeded() => null,
      VaultDeleted() => VaultPath.root,
    };
    if (path == VaultPath.root) return;
    _tail = _tail
        .then<void>(
          (_) => path == null
              ? protection.protectFolder(session.root, level)
              : protection.protectFiles(['${session.root}/${path.value}'], level),
        )
        .catchError((Object _) {});
  }

  Future<void> _apply(VaultSession session, {required bool on}) async {
    final protection = ref.read(fileProtectionProvider);
    if (!protection.isSupported) return;
    final level = on
        ? ProtectionClass.completeUnlessOpen
        : ProtectionClass.completeUntilFirstUserAuthentication;
    if (session.indexPath case final index?) {
      await protection.protectFiles([index, '$index-wal', '$index-shm'], level);
    }
    final held = session.record.kind == VaultKind.folder
        ? !on
        : await protection.protectFolder(session.root, level);
    if (ref.mounted && identical(session, _session) && _on == on) state = held;
  }
}
