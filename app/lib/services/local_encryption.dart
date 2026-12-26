// Encryption of a local vault (ENCRYPTION.md "Local vaults"): every file on disk in git-crypt's format, the
// marker `.noteduo/encryption.json` naming the key. Turning it on or off is resumable: the marker
// is written first, the sweep is idempotent, and `resume` (when the vault opens) finishes an
// interrupted one. Git vaults are plain here and encrypted in the repository (`SyncController`).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord, VaultKeyStore;
import 'package:sync/sync.dart' show GitCryptFileCipher;
import 'package:vault/vault.dart';

/// The vault is encrypted and its key isn't on this device: it opens once the key is entered.
final class VaultLocked implements Exception {
  const VaultLocked(this.marker);

  final VaultEncryptionMarker marker;

  @override
  String toString() => 'VaultLocked(${marker.keyFingerprint})';
}

/// Reads [vault]'s marker before anything else is read and installs its cipher: the
/// encryption of a local vault, or [VaultLocked] when the key isn't in [keys].
Future<LocalEncryption> openLocalEncryption(
  Vault vault,
  FileSystem fs,
  VaultKeyStore keys, {
  bool fixed = false,
}) async {
  final marker = await Vault.encryptionMarker(fs);
  if (marker != null) {
    final record = await keys.byFingerprint(marker.keyFingerprint);
    if (record == null) throw VaultLocked(marker);
    await vault.setCipher(GitCryptFileCipher(record.key, encryptsWrites: !marker.isTurningOff));
  }
  return LocalEncryption._(vault, keys, marker, fixed: fixed);
}

enum LocalEncryptionPhase { off, on, encrypting, decrypting }

@immutable
final class LocalEncryptionState {
  const LocalEncryptionState(this.phase, {this.done = 0, this.total = 0, this.unencrypted = const []});

  final LocalEncryptionPhase phase;

  /// Files converted so far, out of [total], while encrypting or decrypting.
  final int done;
  final int total;

  /// Files other apps put in the folder that aren't encrypted yet.
  final List<VaultPath> unencrypted;

  bool get isConverting =>
      phase == LocalEncryptionPhase.encrypting || phase == LocalEncryptionPhase.decrypting;
}

/// The open local vault's encryption: its state, turning it on and off. One change at a time.
final class LocalEncryption {
  LocalEncryption._(this.vault, this.keys, this._marker, {required this.fixed})
    : state = ValueNotifier(
        LocalEncryptionState(_marker == null ? LocalEncryptionPhase.off : LocalEncryptionPhase.on),
      );

  final Vault vault;
  final VaultKeyStore keys;

  /// A folder the user picked: other apps read its files, so they aren't encrypted or decrypted
  /// all at once here. What is written into an encrypted one is encrypted, as anywhere.
  final bool fixed;
  final ValueNotifier<LocalEncryptionState> state;
  VaultEncryptionMarker? _marker;
  Future<void> _tail = Future.value();
  var _disposed = false;

  bool get isOn => _marker != null;

  /// The key in use (null when off).
  Future<VaultKeyRecord?> keyRecord() async {
    final marker = _marker;
    return marker == null ? null : keys.byFingerprint(marker.keyFingerprint);
  }

  /// When the vault opens: finishes an interrupted turn-off, or encrypts what isn't yet (an
  /// interrupted turn-on, files other apps added). Never throws: what's left waits for the next time.
  Future<void> resume() async {
    try {
      if (_marker?.isTurningOff ?? false) {
        await _serial(() async {
          final record = await keyRecord();
          if (record != null && !fixed) await _turnOff(record);
        });
      } else {
        await encryptNewFiles();
      }
    } on Object {
      // The vault closed, or a file couldn't be converted: `unencrypted` lists what's left.
    }
  }

  /// Encrypts files in the folder that aren't yet (dropped in by other apps).
  Future<void> encryptNewFiles() => _serial(() async {
    final record = await keyRecord();
    if (record == null || fixed || _marker!.isTurningOff) return;
    final cipher = GitCryptFileCipher(record.key);
    try {
      await vault.convertAllFiles(encrypt: true, cipher: cipher);
    } finally {
      _set(LocalEncryptionState(LocalEncryptionPhase.on, unencrypted: await vault.unencryptedFiles(cipher)));
    }
  });

  /// Encrypts every file with [record]'s key, saved to the Keychain first. When it stops
  /// half-way (an error, the app quits), the vault stays encrypted and the next open finishes.
  Future<void> turnOn(VaultKeyRecord record) => _serial(() async {
    if (fixed || _marker != null) return;
    await keys.save(record);
    final marker = VaultEncryptionMarker(keyFingerprint: record.fingerprint);
    await vault.writeEncryptionMarker(marker);
    _marker = marker;
    final cipher = GitCryptFileCipher(record.key);
    await vault.setCipher(cipher);
    try {
      await _convert(cipher, encrypt: true);
    } finally {
      _set(const LocalEncryptionState(LocalEncryptionPhase.on));
    }
  });

  /// Decrypts every file; the marker goes last. The key stays in the Keychain.
  Future<void> turnOff() => _serial(() async {
    final record = await keyRecord();
    if (record == null || fixed) return;
    await _turnOff(record);
  });

  Future<void> _turnOff(VaultKeyRecord record) async {
    final marker = (_marker ?? VaultEncryptionMarker(keyFingerprint: record.fingerprint)).turningOff();
    await vault.writeEncryptionMarker(marker);
    _marker = marker;
    await vault.setCipher(GitCryptFileCipher(record.key, encryptsWrites: false));
    try {
      await _convert(GitCryptFileCipher(record.key), encrypt: false);
    } on Object {
      _set(const LocalEncryptionState(LocalEncryptionPhase.on));
      rethrow;
    }
    await vault.writeEncryptionMarker(null);
    _marker = null;
    await vault.setCipher(null);
    _set(const LocalEncryptionState(LocalEncryptionPhase.off));
  }

  Future<void> _convert(GitCryptFileCipher cipher, {required bool encrypt}) {
    final phase = encrypt ? LocalEncryptionPhase.encrypting : LocalEncryptionPhase.decrypting;
    _set(LocalEncryptionState(phase));
    return vault.convertAllFiles(
      encrypt: encrypt,
      cipher: cipher,
      progress: (done, total) => _set(LocalEncryptionState(phase, done: done, total: total)),
    );
  }

  void _set(LocalEncryptionState next) {
    if (!_disposed) state.value = next;
  }

  Future<void> _serial(Future<void> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  void dispose() {
    _disposed = true;
    state.dispose();
  }
}
