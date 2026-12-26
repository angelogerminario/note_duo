// Colours as theme files write them (FILE_FORMATS.md "The theme document"): `#RRGGBB`, or
// `#RRGGBBAA` with an alpha. The short forms `#RGB` and `#RGBA` are read too.

/// The colour [text] spells, as `0xAARRGGBB`; null when it isn't one.
int? parseHexColor(String text) {
  final match = RegExp(r'^#([0-9a-fA-F]+)$').firstMatch(text.trim());
  if (match == null) return null;
  var digits = match[1]!;
  if (digits.length == 3 || digits.length == 4) digits = [for (final d in digits.split('')) '$d$d'].join();
  if (digits.length == 6) digits = '${digits}FF';
  if (digits.length != 8) return null;
  return int.parse('${digits.substring(6)}${digits.substring(0, 6)}', radix: 16);
}

/// `#RRGGBB` of [argb], or `#RRGGBBAA` when it isn't opaque.
String hexOfArgb(int argb) {
  String two(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
  final a = argb >>> 24 & 0xFF, rgb = argb & 0xFFFFFF;
  final hex = '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  return a == 0xFF ? hex : '$hex${two(a)}';
}
