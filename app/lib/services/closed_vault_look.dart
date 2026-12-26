import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import 'app_directories.dart';
import 'vault_appearance.dart';
import 'vault_record.dart';
import 'vault_registry.dart' show noRetry;
import 'vault_themes.dart';

/// The look and the themes kept in a listed vault's folder, open or not (an empty look: the
/// default one); null where they can't be read: a folder picked in Files, an encrypted vault.
final closedVaultLookProvider = FutureProvider.autoDispose
    .family<({Map<String, Object?> look, VaultThemes themes})?, VaultRecord>((ref, record) async {
      if (record.kind == VaultKind.folder) return null;
      final dirs = await ref.watch(appDirectoriesProvider.future);
      final folder = '${dirs.documents}/${record.folderName}/.noteduo';
      try {
        final look = await _json('$folder/${VaultAppearance.fileName}.json');
        final themes = await _json('$folder/${VaultThemesStore.fileName}.json');
        return (
          look: look is Map<String, Object?> ? look : const <String, Object?>{},
          themes: VaultThemes.fromJson(themes),
        );
      } on Object {
        return null;
      }
    }, retry: noRetry);

Future<Object?> _json(String path) async {
  try {
    return jsonDecode(await File(path).readAsString());
  } on PathNotFoundException {
    return null;
  }
}
