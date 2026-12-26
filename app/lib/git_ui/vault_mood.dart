import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'sync_words.dart';

/// How the open vault's sync is, for its picture: what the cat does, and the
/// same in words, for the list of vaults and a screen reader.
enum VaultMood {
  saved(CatMood.calm, 'Saved'),
  syncing(CatMood.busy, 'Syncing'),
  offline(CatMood.asleep, 'No connection'),
  needsYou(CatMood.hurt, 'Needs you');

  const VaultMood(this.cat, this.words);

  final CatMood cat;
  final String words;

  /// What needs the user goes before all else, also while it syncs.
  static VaultMood of(SyncState s) {
    if (syncNeedsAttention(s)) return needsYou;
    if (s.phase.isBusy) return syncing;
    return switch (s.problem) {
      null || SyncReadOnly() => saved,
      _ => offline,
    };
  }
}

/// The open vault's; null where it isn't a git one.
final vaultMoodProvider = Provider.autoDispose<VaultMood?>(
  (ref) => switch (ref.watch(syncStateProvider).value) {
    final s? => VaultMood.of(s),
    null => null,
  },
);
