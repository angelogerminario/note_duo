import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import 'open_vault.dart';
import 'settled_changes.dart';

/// Every visible item of the open vault, folders included, in Finder's order by path: the
/// library's tree, Home and the folder pickers read it. Listed again shortly after items
/// come, go or move (a burst of events, a folder moved, gives one listing).
final vaultItemsProvider = FutureProvider.autoDispose<List<VaultItem>>((ref) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return const [];
  onSettledChanges(ref, session.vault.changes.where((c) => c is! VaultModified), ref.invalidateSelf);
  return session.vault.allItems();
}, retry: (_, _) => null);
