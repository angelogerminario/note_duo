import 'dart:io';
import 'dart:typed_data';

/// Fixtures were made by the real git-crypt 0.8.0: a throwaway key, plaintexts and
/// their blobs.
Uint8List fixture(String name) => File('test/fixtures/$name').readAsBytesSync();

const samples = ['empty.md', 'short.md', 'note.md', 'binary.bin'];

Uint8List bytesOfHex(String hex) =>
    Uint8List.fromList([for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);

String hexOfBytes(List<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
