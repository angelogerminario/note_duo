import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import 'note_actions.dart';
import 'open_vault.dart';

/// The open vault's settings (`.noteduo/vault.json`: they travel with the vault), as last
/// saved; null while no vault is open. A read-only vault (a picked folder) shows its own and
/// writes none.
final vaultConfigProvider = NotifierProvider<VaultConfigNotifier, VaultConfig?>(VaultConfigNotifier.new);

class VaultConfigNotifier extends Notifier<VaultConfig?> {
  Future<void> _saving = Future.value();

  @override
  VaultConfig? build() => ref.watch(openVaultProvider.select((s) => s.value))?.config;

  /// Applies [edit] and writes `vault.json`; fails with [VaultReadOnly] in a read-only
  /// vault, before anything changes. Saves run one after another.
  Future<void> change(VaultConfig Function(VaultConfig) edit) async {
    final session = ref.read(openVaultProvider).value;
    final current = state;
    if (session == null || current == null) return;
    if (session.readOnly) throw const VaultReadOnly();
    final next = edit(current);
    if (next == current) return;
    state = next;
    final write = _saving
        .catchError((Object _) {})
        .then((_) => session.vault.writeMetadata(VaultConfig.fileName, next.toJson()));
    _saving = write;
    return write;
  }

  /// Keeps the writing guide in the vault or takes it away ([VaultGuide.settleWritingGuide]).
  Future<void> setWritingGuide({required bool on}) async {
    final vault = ref.read(openVaultProvider).value?.vault;
    await change((c) => c.withWritingGuide(on: on));
    await vault?.settleWritingGuide(on: on);
  }
}
