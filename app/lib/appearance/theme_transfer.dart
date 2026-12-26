import 'dart:convert';

import 'package:duo_ui/duo_ui.dart';
import 'package:theme_files/theme_files.dart';

import '../platform/theme_files.dart';
import '../services/web_fetch.dart';

// A theme in and out of the app (FILE_FORMATS.md "Themes", internal 1244, 1903): a Note Duo theme
// file, read from a file, a link or pasted, with the fonts it names that the app lacks.

/// A theme read for adding: the theme, named, and the fonts to fetch into the vault for it
/// (Google Fonts' families the app doesn't bundle and the vault doesn't have yet).
typedef ThemeImport = ({ThemeDoc doc, List<String> fonts});

/// Reads [input] as a theme: a link's fetched through [web], else the text itself. Its name: its
/// own, else the link's or [fileName]'s, else "Imported Theme". The fonts it names that are neither
/// bundled nor in [vaultFonts] are the import's `fonts`, drawn once fetched. Throws a
/// [FormatException] or a `WebFetchFailure`, each with words for people.
Future<ThemeImport> readThemeInput(
  String input, {
  required WebFetch web,
  Set<String> vaultFonts = const {},
  String? fileName,
}) async {
  var text = input;
  String? name = fileName == null ? null : themeNameOfFile(fileName), source;
  if (themeLink(input) case final link?) {
    text = utf8.decode(await web(link), allowMalformed: true);
    name = themeNameFromLink(link);
    source = '$link';
  }
  final doc = readThemeFile(text, name: name, source: source);
  final fonts = fontsToFetch(
    {...doc.fonts.names, ...doc.darkFonts.names},
    has: (family) =>
        themeFont(family) != null || vaultFonts.any((f) => f.toLowerCase() == family.toLowerCase()),
  );
  return (doc: doc.name == null ? doc.copyWith(name: 'Imported Theme') : doc, fonts: fonts);
}

/// Saves [doc] as `<Name>.theme.json` where the user picks; false when cancelled.
Future<bool> exportTheme(ThemeFiles files, ThemeDoc doc) =>
    files.save(themeFileName(doc), themeFileText(doc));

/// The name of a theme read from [fileName] (`Ocean.theme.json`): without its extensions.
String themeNameOfFile(String fileName) =>
    fileName.replaceFirst(RegExp(r'(\.theme)?\.(json|txt)$', caseSensitive: false), '').trim();
