import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../services/services.dart';
import 'theme_transfer.dart';

/// A theme of the vault ready to use: its id in it (`vault:` not included) and name,
/// whether it was there already (nothing was added), and the fonts that couldn't be downloaded.
typedef KeptTheme = ({String id, String name, bool wasThere, List<String> missing});

/// Reads themes and keeps them in the open vault.
final themeImporterProvider = Provider<ThemeImporter>(ThemeImporter.new);

class ThemeImporter {
  const ThemeImporter(this._ref);

  final Ref _ref;

  /// [input] as a theme ([readThemeInput]): a link's is downloaded.
  Future<ThemeImport> read(String input, {String? fileName}) => readThemeInput(
    input,
    web: _ref.read(webFetchProvider),
    vaultFonts: _ref.read(vaultFontsProvider).value ?? const {},
    fileName: fileName,
  );

  /// The vault's theme that is [doc], whatever its name and where it came from; null when there is none.
  KeptTheme? lookingAs(ThemeDoc doc) {
    ThemeDoc plain(ThemeDoc doc) => doc.copyWith(name: '', source: '');
    final wanted = plain(doc);
    final vault = _ref.read(vaultThemesProvider).value ?? const VaultThemes();
    for (final MapEntry(:key, :value) in vault.themes.entries) {
      if (plain(value) == wanted) {
        return (id: key, name: value.name ?? key, wasThere: true, missing: const []);
      }
    }
    return null;
  }

  /// Keeps [theme] in the vault as [name], its fonts first; the one it has already when one looks
  /// the same. Null without a vault, or once [wanted] says no (its page was closed meanwhile).
  Future<KeptTheme?> keep(ThemeImport theme, {required String name, bool Function()? wanted}) async {
    if (lookingAs(theme.doc) case final own?) return own;
    var missing = const <String>[];
    if (theme.fonts.isNotEmpty) {
      final have = await _ref.read(vaultFontsProvider.notifier).fetch(theme.fonts);
      bool kept(String f) => have.any((h) => h.toLowerCase() == f.toLowerCase());
      missing = [
        for (final f in theme.fonts)
          if (!kept(f)) f,
      ];
    }
    if (!(wanted?.call() ?? true)) return null;
    final id = await _ref.read(vaultThemesProvider.notifier).add(theme.doc.copyWith(name: name));
    return id == null ? null : (id: id, name: name, wasThere: false, missing: missing);
  }
}

/// Why [error] kept a theme from being read, in words.
String themeProblem(Object error) => switch (error) {
  FormatException(:final message) => message,
  WebFetchFailure(:final message) => message,
  _ => 'This can’t be read as a theme.',
};

/// What became of [theme], in words.
String keptThemeNotice(KeptTheme theme) => switch (theme) {
  (:final name, wasThere: true, id: _, missing: _) => '“$name” is in this vault already.',
  (:final name, missing: [], id: _, wasThere: _) => 'Added “$name” to this vault.',
  (:final name, :final missing, id: _, wasThere: _) =>
    'Added “$name” to this vault. ${missing.join(', ')} couldn’t be downloaded, so a default '
        'font is used.',
};
