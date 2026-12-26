import 'dart:convert';
import 'dart:io';

import 'atomic_file.dart';

/// Which local vaults are encrypted, as this device last saw them: vault id → its key's fingerprint.
/// The mark in the vault's folder can be changed by anyone who can write there; this can't, so the
/// app asks when the two differ (internal 1932).
abstract interface class KnownEncryption {
  Future<String?> of(String vaultId);

  /// [fingerprint] null: not encrypted, or not a local vault any more.
  Future<void> set(String vaultId, String? fingerprint);
}

final class MemoryKnownEncryption implements KnownEncryption {
  final all = <String, String>{};

  @override
  Future<String?> of(String vaultId) async => all[vaultId];

  @override
  Future<void> set(String vaultId, String? fingerprint) async {
    if (fingerprint == null) {
      all.remove(vaultId);
    } else {
      all[vaultId] = fingerprint;
    }
  }
}

/// Kept in a file of the app's own folder.
final class FileKnownEncryption implements KnownEncryption {
  FileKnownEncryption(this.path);

  final String path;
  Future<void> _tail = Future.value();

  Future<Map<String, String>> _read() async {
    try {
      final json = jsonDecode(await File(path).readAsString());
      return {
        if (json is Map)
          for (final MapEntry(:key, :value) in json.entries)
            if (key is String && value is String) key: value,
      };
    } on PathNotFoundException {
      return {};
    } on FormatException {
      return {};
    }
  }

  @override
  Future<String?> of(String vaultId) async {
    await _tail;
    return (await _read())[vaultId];
  }

  @override
  Future<void> set(String vaultId, String? fingerprint) {
    final done = _tail.then((_) async {
      final all = await _read();
      if (all[vaultId] == fingerprint) return;
      if (fingerprint == null) {
        all.remove(vaultId);
      } else {
        all[vaultId] = fingerprint;
      }
      await writeFileAtomically(path, jsonEncode(all));
    });
    _tail = done.then((_) {}, onError: (Object _) {});
    return done;
  }
}
