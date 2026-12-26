import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'open_vault.dart';
import 'vault_appearance.dart';
import 'vault_themes.dart';

/// The vault just added from a folder or a repository, by its id, until it is known to have a look of
/// its own or was given a colour; null: none.
final addedVaultProvider = NotifierProvider<AddedVault, String?>(AddedVault.new);

class AddedVault extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? id) => state = id;
}

/// Whether the open vault is to be given a colour before it shows: it was just added here and has
/// neither a look nor themes of its own.
/// Null while its files are read. One that can't be written isn't asked about.
final vaultNeedsColorProvider = Provider<bool?>((ref) {
  final added = ref.watch(addedVaultProvider);
  final session = ref.watch(openVaultProvider).value;
  if (added == null || session == null || session.record.id != added || session.readOnly) return false;
  final look = ref.watch(vaultAppearanceProvider), themes = ref.watch(vaultThemesProvider);
  if (look.isLoading || themes.isLoading) return null;
  return look.value == null && (themes.value?.themes.isEmpty ?? true);
});
