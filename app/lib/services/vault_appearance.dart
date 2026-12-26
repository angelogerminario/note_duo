import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import 'open_vault.dart';
import 'save_problems.dart';
import 'settled_changes.dart';
import 'vault_session.dart';

/// The open vault's look (`.noteduo/appearance.json`, FILE_FORMATS.md "Appearance": in the vault, so every device that opens it has it),
/// as its JSON; null without a vault or a file, or while it is read. Read
/// again when the file changes (another device through sync, another app). The theme's
/// options read it (`design/theme_choice.dart`); this only keeps the file.
final vaultAppearanceProvider = AsyncNotifierProvider<VaultAppearance, Map<String, Object?>?>(
  VaultAppearance.new,
  retry: (_, _) => null,
);

class VaultAppearance extends AsyncNotifier<Map<String, Object?>?> {
  /// The file's name in `.noteduo/`.
  static const fileName = 'appearance';

  static final path = Vault.metadataFolder.child('$fileName.json')!;

  Future<void> _saving = Future.value();

  @override
  Future<Map<String, Object?>?> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return null;
    onMetadataChange(ref, session, path, () => _reread(session));
    return _read(session);
  }

  static Future<Map<String, Object?>?> _read(VaultSession session) async {
    try {
      final json = await session.vault.readMetadata(fileName);
      return json is Map<String, Object?> ? json : null;
    } on Object {
      return null; // unreadable: the device's look
    }
  }

  Future<void> _reread(VaultSession session) async {
    final json = await _read(session);
    if (ref.mounted && ref.read(openVaultProvider).value == session) state = AsyncData(json);
  }

  /// Keeps [look] (merged over the file's other keys; a key it sets to null taken out) as the
  /// vault's: written to the file in a writable vault, only held for this session in a
  /// read-only one (a picked folder gets no `.noteduo`). Saves run one after another; a
  /// failed one keeps the look for the session.
  Future<void> save(Map<String, Object?> look) async {
    final session = ref.read(openVaultProvider).value;
    if (session == null) return;
    final next = {...?state.value, ...look}..removeWhere((_, value) => value == null);
    state = AsyncData(next);
    if (session.readOnly) return;
    final write = _saving
        .catchError((Object _) {})
        .then((_) => session.vault.writeMetadata(fileName, next))
        .catchError((Object error, StackTrace stack) {
          if (ref.mounted) ref.read(saveProblemsProvider.notifier).report('the vault’s look', error, stack);
        });
    _saving = write;
    return write;
  }
}

/// Calls [reread] when `.noteduo/<name>.json` at [path] changes in [session]'s vault (another
/// device through sync, another app), 300 ms after the last change; until [ref] is disposed.
void onMetadataChange(Ref ref, VaultSession session, VaultPath path, Future<void> Function() reread) {
  bool matters(VaultChange c) => switch (c) {
    VaultCreated(path: final p) || VaultModified(path: final p) || VaultDeleted(path: final p) => p == path,
    VaultMoved() => false,
    VaultRescanNeeded() => true,
  };
  onSettledChanges(ref, session.vault.changes.where(matters), () => unawaited(reread()));
}
