import 'dart:convert';
import 'dart:typed_data';

import 'package:duo_ui/duo_ui.dart' show themeFonts;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';
import 'package:vault/vault.dart';

import 'open_vault.dart';
import 'vault_session.dart';
import 'web_fetch.dart';

/// Gives Flutter a font: [family] drawn from [files] (one per weight; each file says its own).
typedef FontRegister = Future<void> Function(String family, List<Uint8List> files);

/// Flutter's font loader; tests note what would be loaded instead.
final fontRegisterProvider = Provider<FontRegister>((ref) => _register);

Future<void> _register(String family, List<Uint8List> files) {
  final loader = FontLoader(family);
  for (final bytes in files) {
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  return loader.load();
}

/// The fonts kept in the open vault (`.noteduo/fonts/`, FILE_FORMATS.md "Themes"; internal
/// 1243): a theme's fonts the app doesn't bundle, downloaded from Google Fonts when the theme
/// was added, so every device that opens the vault draws them. The families, each loaded for
/// drawing under its own name; none without a vault.
final vaultFontsProvider = AsyncNotifierProvider<VaultFonts, Set<String>>(
  VaultFonts.new,
  retry: (_, _) => null,
);

class VaultFonts extends AsyncNotifier<Set<String>> {
  static const folder = 'fonts';

  /// The biggest font file, and all of them together (a Chinese font has some 10 MB a weight).
  static const _largest = 32 << 20, _most = 128 << 20;

  /// Whether [family] is one of the app's or the device's: a vault's font under that name would be drawn
  /// in its place, in menus and questions too.
  static bool _isAppsOwn(String family) {
    final name = family.toLowerCase();
    return name.startsWith('.') ||
        name.startsWith('cupertino') ||
        themeFonts.any((f) => f.name.toLowerCase() == name || f.family.toLowerCase() == name);
  }

  @override
  Future<Set<String>> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return const {};
    return _load(session);
  }

  Future<Set<String>> _load(VaultSession session) async {
    final List<String> names;
    try {
      names = await session.vault.metadataFiles(folder);
    } on Object {
      return const {}; // unreadable: none
    }
    final byFamily = <String, List<String>>{};
    for (final name in names) {
      if (fontFileFamily(name) case final family? when !_isAppsOwn(family)) {
        (byFamily[family] ??= []).add(name);
      }
    }
    final register = ref.read(fontRegisterProvider);
    final loaded = <String>{};
    var total = 0;
    for (final MapEntry(key: family, value: files) in byFamily.entries) {
      try {
        final fonts = <Uint8List>[];
        for (final f in files) {
          final size = await session.vault.metadataFileSize(folder, f);
          if (size > _largest || (total += size) > _most) throw const FormatException('Too big for a font');
          fonts.add(await session.vault.readMetadataFile(folder, f));
        }
        await register(family, fonts);
        loaded.add(family);
      } on Object {
        // A file that isn't a font, or unreadable: that family draws in the theme's fallback.
      }
    }
    return loaded;
  }

  /// Downloads each of [families] the vault lacks from Google Fonts into the vault and loads
  /// them; the vault's families after. A family Google Fonts doesn't have (a system font), or
  /// a download that fails, is left out: the theme draws it in a bundled font of its kind.
  /// Without a writable vault, nothing is kept.
  Future<Set<String>> fetch(Iterable<String> families) async {
    final session = ref.read(openVaultProvider).value;
    final have = await future;
    if (session == null || session.readOnly) return have;
    final web = ref.read(webFetchProvider);
    var added = false;
    for (final family in families.toSet()) {
      if (have.any((f) => f.toLowerCase() == family.toLowerCase())) continue;
      final files = await _fontFiles(web, family);
      for (final file in files) {
        try {
          await session.vault.writeMetadataFile(
            folder,
            fontFileName(family, file.weight),
            await web(file.url),
          );
          added = true;
        } on Object {
          // One weight missing: the others still draw.
        }
      }
    }
    if (!added) return have;
    final now = await _load(session);
    if (ref.mounted && ref.read(openVaultProvider).value == session) state = AsyncData(now);
    return now;
  }

  /// [family]'s files on Google Fonts in the most weights it has; none when it has no such
  /// family or can't be reached.
  static Future<List<FontFile>> _fontFiles(WebFetch web, String family) async {
    for (final weights in googleFontWeights) {
      try {
        final files = fontFilesIn(utf8.decode(await web(googleFontsCss(family, weights))));
        if (files.isNotEmpty) return files;
      } on WebFetchFailure catch (e) {
        // The API refuses weights the family lacks (400): fewer next.
        if (e.status != 400) return const [];
      } on Object {
        return const [];
      }
    }
    return const [];
  }
}
