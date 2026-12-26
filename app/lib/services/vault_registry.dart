import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/folder_access.dart';
import 'app_directories.dart';
import 'error_log.dart';
import 'git/git_accounts.dart';
import 'git/vault_keys.dart';
import 'git/vault_sync.dart';
import 'local_vault_host.dart';
import 'vault_record.dart';
import 'vault_registry_store.dart';
import 'vault_session.dart';

/// A failed vault provider stays failed until the user acts (Riverpod 3 retries by default).
Duration? noRetry(int retryCount, Object error) => null;

/// The vault list's file; widget tests override it with a [MemoryVaultRegistryStore].
final vaultRegistryStoreProvider = FutureProvider<VaultRegistryStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return FileVaultRegistryStore('${dirs.support}/vaults.json');
});

/// Makes, picks, opens and forgets vaults; widget tests override it with a fake.
final vaultHostProvider = FutureProvider<VaultHost>(
  (ref) async => LocalVaultHost(
    dirs: await ref.watch(appDirectoriesProvider.future),
    folders: ref.watch(folderAccessProvider),
    git: ref.watch(gitEngineProvider),
    accounts: await ref.watch(gitAccountsProvider.future),
    keys: ref.watch(vaultKeyStoreProvider),
    onTrouble: (error, stack, during) => unawaited(
      ref
          .read(errorLogProvider.future)
          .then((log) => log.record(error, stack, context: during))
          .catchError((Object _) {}),
    ),
  ),
);

/// Every vault the user added and the one to open at launch, stored on the device.
final vaultRegistryProvider = AsyncNotifierProvider<VaultRegistry, VaultList>(
  VaultRegistry.new,
  retry: noRetry,
);

class VaultRegistry extends AsyncNotifier<VaultList> {
  @override
  Future<VaultList> build() async {
    final store = await ref.watch(vaultRegistryStoreProvider.future);
    final list = await store.load();
    // Index caches of vaults removed earlier (or lost with an unreadable list) are dropped.
    final host = await ref.read(vaultHostProvider.future);
    await host.removeStaleCaches(list.vaults.map((v) => v.id));
    return list;
  }

  Future<void> _set(VaultList next) async {
    state = AsyncData(next);
    await (await ref.read(vaultRegistryStoreProvider.future)).save(next);
  }

  /// Adds [record] (or replaces it, by id) and makes it the vault to open at launch.
  Future<void> setCurrent(VaultRecord record) async => _set((await future).withCurrent(record));

  /// Replaces a listed record (a refreshed bookmark, a new name).
  Future<void> replace(VaultRecord record) async => _set((await future).updated(record));

  Future<void> remove(String id) async => _set((await future).without(id));
}
