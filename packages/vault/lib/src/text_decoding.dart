import 'dart:convert';
import 'dart:typed_data';

/// Note text from file bytes: UTF-8 (a BOM dropped) → UTF-16 with a BOM → Windows-1252 →
/// UTF-8 with replacement characters. Line endings stay as they are.
String decodeText(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) || (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    final little = bytes[0] == 0xFF;
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add(little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return _windows1252(bytes);
  }
}

/// UTF-8 without a BOM.
Uint8List encodeText(String text) => Uint8List.fromList(utf8.encode(text));

// Windows-1252 0x80–0x9F; the five undefined bytes map to themselves (as C1 controls).
const _cp1252 = [
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039,
  0x0152, 0x8D, 0x017D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];

String _windows1252(Uint8List bytes) => String.fromCharCodes(
    [for (final b in bytes) b >= 0x80 && b <= 0x9F ? _cp1252[b - 0x80] : b]);
