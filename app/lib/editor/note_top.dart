import 'dart:typed_data';

import 'package:vault/vault.dart';

const _topBytes = 16 * 1024;

/// The first lines of the note at [path], for a look at it. Reading (and decrypting) a big file is off
/// the UI isolate; only its top becomes text here: a note can be megabytes long.
Future<String> readNoteTop(Vault vault, VaultPath path) async =>
    decodeText(topOf(await vault.readBytes(path)));

/// The first [length] bytes of a file, cut where a line ends (never inside a letter).
Uint8List topOf(Uint8List bytes, [int length = _topBytes]) {
  if (bytes.length <= length) return bytes;
  final end = bytes.lastIndexOf(0x0A, length);
  return Uint8List.sublistView(bytes, 0, end < 0 ? length : end + 1);
}
