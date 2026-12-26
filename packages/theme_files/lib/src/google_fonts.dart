// A theme's fonts from Google Fonts (FILE_FORMATS.md "Themes", internal 1243): the app asks
// its CSS API for a family, reads the font files' addresses from the answer and keeps the files
// in the vault's `.noteduo/fonts/` as `<Family>-<weight>.ttf`. The network is the app's; this
// is the part that is text.

/// The weights asked for, most first: a family lacking one makes the API refuse the whole
/// request, so fewer next, then the family's own (no weight).
const googleFontWeights = [
  [400, 500, 600, 700],
  [400, 700],
  <int>[],
];

/// Google Fonts' CSS for [family] in [weights] (none: the family's default). Asked for without
/// a browser's user agent, the API answers with TrueType files, which every platform loads.
Uri googleFontsCss(String family, [List<int> weights = const []]) {
  final name = family.trim().replaceAll(RegExp(r'\s+'), '+');
  final axis = weights.isEmpty ? '' : ':wght@${weights.join(';')}';
  return Uri.parse('https://fonts.googleapis.com/css2?family=$name$axis');
}

/// One font file in Google Fonts' CSS: its weight and address.
typedef FontFile = ({int weight, Uri url});

/// The upright font files in Google Fonts' [css], one per address (a variable font's file
/// serves every weight: the lightest asked for names it), lightest first.
List<FontFile> fontFilesIn(String css) {
  final byUrl = <String, int>{};
  for (final face in RegExp(r'@font-face\s*\{([^}]*)\}').allMatches(css)) {
    final body = face[1]!;
    if (RegExp(r'font-style:\s*italic').hasMatch(body)) continue;
    final url = RegExp(r'''src:\s*url\(\s*['"]?([^'")\s]+)['"]?\s*\)''').firstMatch(body)?[1];
    if (url == null || !url.startsWith('https://')) continue;
    final weight = int.tryParse(RegExp(r'font-weight:\s*(\d+)').firstMatch(body)?[1] ?? '') ?? 400;
    byUrl.update(url, (w) => w < weight ? w : weight, ifAbsent: () => weight);
  }
  return [for (final e in byUrl.entries) (weight: e.value, url: Uri.parse(e.key))]
    ..sort((a, b) => a.weight.compareTo(b.weight));
}

/// The file a font of [family] in [weight] is kept in: `Lora-700.ttf`, `Architects
/// Daughter-400.ttf`.
String fontFileName(String family, int weight) =>
    '${family.trim().replaceAll(RegExp(r'[/\\:]'), ' ')}-$weight.ttf';

/// The family a kept font file is of (its name before the last `-`), or null for a file that
/// isn't one ([fontFileName]).
String? fontFileFamily(String fileName) =>
    RegExp(r'^(.+)-\d{3}\.(?:ttf|otf)$', caseSensitive: false).firstMatch(fileName)?[1];

/// The fonts an import fetches of the [families] a theme names: not the device's own (Arial,
/// Menlo), nor one [has] (bundled or already in the vault). In order, none twice.
List<String> fontsToFetch(Iterable<String> families, {required bool Function(String family) has}) {
  final seen = <String>{};
  return [
    for (final family in families)
      if (!_systemFamilies.contains(family.toLowerCase()) && !has(family) && seen.add(family.toLowerCase()))
        family,
  ];
}

/// Fonts of a device's own, never on Google Fonts.
const _systemFamilies = {
  'arial',
  'helvetica',
  'helvetica neue',
  'segoe ui',
  'georgia',
  'times',
  'times new roman',
  'courier',
  'courier new',
  'menlo',
  'monaco',
  'consolas',
  'sf mono',
  'sfmono-regular',
  'sf pro',
  'sf pro text',
  'sf pro display',
  'apple color emoji',
  'segoe ui emoji',
  'segoe ui symbol',
  'noto color emoji',
  'liberation mono',
  'lucida console',
  'verdana',
  'tahoma',
  'trebuchet ms',
};
