import 'dart:convert';

/// A short key for [text], the same wherever the text is the same (FNV-1a with its length): what a
/// device remembers about a piece of a note is kept by it, so the device's file tells nothing of
/// the note.
String shortKey(String text) {
  final bytes = utf8.encode(text);
  var hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return '${hash.toRadixString(16)}-${bytes.length}';
}
