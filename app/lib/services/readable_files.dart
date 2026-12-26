import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../platform/file_protection.dart';
import 'app_directories.dart';
import 'open_vault.dart';

/// A vault file on disk for another view to read (its own app, the share sheet), and what to
/// call when that view is done with it.
typedef ReadableFile = ({String path, Future<void> Function() done});

/// The open vault's files for other views: the file itself, or in an encrypted local vault (its
/// files are git-crypt's ciphertext on disk) a decrypted copy in [folder], unreadable while the
/// phone is locked (ENCRYPTION.md "Locked iPhones and iPads"). A copy goes when its view is done, and every copy when the
/// vault closes or the app starts again.
final class ReadableFiles {
  ReadableFiles({
    required this.root,
    required this.encrypted,
    required this.read,
    required this.folder,
    required this.protection,
  });

  /// The vault's folder on disk.
  final String root;

  /// Whether the vault's files are ciphertext on disk now (encryption can be turned on and off
  /// while it is open).
  final bool Function() encrypted;

  /// A file's plain bytes, through the vault.
  final Future<Uint8List> Function(VaultPath path) read;

  /// Where decrypted copies go (`Caches/decrypted`).
  final String folder;
  final FileProtection protection;

  late final Future<void> _cleared = removeAll(); // a copy left by a crash or the last vault

  static final _random = Random();

  /// [path] on disk.
  Future<ReadableFile> open(VaultPath path) async {
    if (!encrypted()) {
      final base = root.endsWith('/') ? root : '$root/';
      return (path: '$base${path.value}', done: () async {});
    }
    await _cleared;
    final bytes = await read(path);
    final id = List.generate(4, (_) => _random.nextInt(1 << 32).toRadixString(16)).join();
    final dir = Directory('$folder/$id');
    await dir.create(recursive: true);
    final file = File('${dir.path}/${path.name}');
    await file.writeAsBytes(bytes, flush: true);
    await protection.protectFiles([file.path], ProtectionClass.completeUnlessOpen);
    return (path: file.path, done: () => _remove(dir));
  }

  /// Every decrypted copy.
  Future<void> removeAll() => _remove(Directory(folder));

  static Future<void> _remove(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Gone already, or the system's to clear (Caches).
    }
  }
}

/// [ReadableFiles] for the open vault; null while none is open. The last vault's copies go
/// when another opens.
final readableFilesProvider = Provider<ReadableFiles?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final dirs = ref.watch(appDirectoriesProvider).value;
  if (session == null || dirs == null) return null;
  final files = ReadableFiles(
    root: session.root,
    encrypted: () => session.encryption?.isOn ?? false,
    read: session.vault.readBytes,
    folder: '${dirs.caches}/decrypted',
    protection: ref.watch(fileProtectionProvider),
  );
  ref.onDispose(() => unawaited(files.removeAll()));
  return files;
});
