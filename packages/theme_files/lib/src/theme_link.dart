// A theme file pasted as a link (FILE_FORMATS.md "Themes"): any address serving one.

/// Where to download the theme [text] links to; null when [text] isn't a link but a theme's
/// JSON (which may hold addresses of its own).
Uri? themeLink(String text) {
  final trimmed = text.trim();
  if (trimmed.contains('{')) return null;
  final match = RegExp(r'''https?://[^\s"'<>]+''').firstMatch(trimmed);
  final uri = match == null ? null : Uri.tryParse(match[0]!);
  return uri == null || uri.host.isEmpty ? null : uri;
}

/// A name from [link], for a theme without one: its file's as words (`deep-sea.theme.json` →
/// `Deep Sea`); null when the link names none.
String? themeNameFromLink(Uri link) {
  final last = link.pathSegments.where((p) => p.isNotEmpty).lastOrNull;
  if (last == null) return null;
  final words = last
      .replaceFirst(RegExp(r'(\.theme)?\.json$', caseSensitive: false), '')
      .split(RegExp('[-_ ]+'))
      .where((w) => w.isNotEmpty);
  if (words.isEmpty) return null;
  return [for (final w in words) '${w[0].toUpperCase()}${w.substring(1)}'].join(' ');
}
