import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';
import 'package:vault/vault.dart';

import 'open_vault.dart';
import 'vault_appearance.dart';
import 'vault_session.dart';

/// The themes imported into the open vault (`.noteduo/themes.json`, FILE_FORMATS.md "Themes"):
/// every device that opens it can pick them. None without a vault; read again when the file
/// changes. In a read-only vault an import is only held for the session.
final vaultThemesProvider = AsyncNotifierProvider<VaultThemesStore, VaultThemes>(
  VaultThemesStore.new,
  retry: (_, _) => null,
);

class VaultThemesStore extends AsyncNotifier<VaultThemes> {
  static const fileName = 'themes';

  static final path = Vault.metadataFolder.child('$fileName.json')!;

  Future<void> _saving = Future.value();

  @override
  Future<VaultThemes> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return const VaultThemes();
    onMetadataChange(ref, session, path, () => _reread(session));
    return _read(session);
  }

  static Future<VaultThemes> _read(VaultSession session) async {
    try {
      return VaultThemes.fromJson(await session.vault.readMetadata(fileName));
    } on Object {
      return const VaultThemes(); // unreadable: none
    }
  }

  Future<void> _reread(VaultSession session) async {
    final themes = await _read(session);
    if (ref.mounted && ref.read(openVaultProvider).value == session) state = AsyncData(themes);
  }

  /// Keeps [doc] in the vault under an id from its name; the id (`vault:` not included), or
  /// null without a vault.
  Future<String?> add(ThemeDoc doc) async {
    if (ref.read(openVaultProvider).value == null) return null;
    final current = await future;
    final id = themeId(doc.name ?? 'Theme', current.themes.keys);
    await _keep(current.withTheme(id, doc));
    return id;
  }

  /// Names theme [id] [name] (its id stays: the vault's look keeps pointing at it).
  Future<void> rename(String id, String name) async {
    final current = await future;
    if (current.themes[id] case final doc?) await _keep(current.withTheme(id, doc.copyWith(name: name)));
  }

  /// Takes theme [id] out of the vault.
  Future<void> remove(String id) async => _keep((await future).without(id));

  Future<void> _keep(VaultThemes themes) {
    final session = ref.read(openVaultProvider).value;
    if (session == null) return Future.value();
    state = AsyncData(themes);
    if (session.readOnly) return Future.value();
    final write = _saving
        .catchError((Object _) {})
        .then((_) => session.vault.writeMetadata(fileName, themes.toJson()))
        .catchError((Object _) {});
    return _saving = write;
  }
}
