// Encryption of a local vault (ENCRYPTION.md "Local vaults"): every file on disk in git-crypt's format, the
// marker `.noteduo/encryption.json` naming the key. Turning it on or off is resumable: the marker
// is written first, the sweep is idempotent, and `resume` (when the vault opens) finishes an
// interrupted one. Git vaults are plain here and encrypted in the repository (`SyncController`).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord, VaultKeyStore;
import 'package:sync/sync.dart' show GitCryptFileCipher;
import 'package:vault/vault.dart';

import 'known_encryption.dart';

/// The vault can't open before the user answers.
sealed class VaultWaits implements Exception {}

/// The vault is encrypted and its key isn't on this device: it opens once the key is entered.
final class VaultLocked implements VaultWaits {
  const VaultLocked(this.marker);

  final VaultEncryptionMarker marker;

  @override
  String toString() => 'VaultLocked(${marker.keyFingerprint})';
}

/// The vault's folder says something else about its encryption than this device remembers: no mark any
/// more, being turned off, or another key. The app writes nothing before the user says which holds.
final class VaultEncryptionChanged implements VaultWaits {
  const VaultEncryptionChanged({required this.known, required this.marker});

  /// The key's fingerprint this device remembers.
  final String known;

  /// What the folder says now; null: not encrypted.
  final VaultEncryptionMarker? marker;

  bool get otherKey => marker != null && !marker!.isTurningOff;

  @override
  String toString() => 'VaultEncryptionChanged';
}

/// Answers [VaultEncryptionChanged] for vault [id] in [fs]: [keep] writes the mark this device
/// remembers again, else the folder's is taken from now on. Taken as not encrypted, files that still are
/// get decrypted as the vault opens, as after an interrupted turn-off.
Future<void> answerEncryption(
  FileSystem fs,
  VaultKeyStore keys,
  KnownEncryption known,
  String id, {
  required bool keep,
}) async {
  final fingerprint = await known.of(id);
  if (fingerprint == null) return;
  final remembered = VaultEncryptionMarker(keyFingerprint: fingerprint);
  if (keep) return _mark(fs, remembered);
  final marker = await Vault.encryptionMarker(fs);
  if (marker != null && !marker.isTurningOff) return known.set(id, marker.keyFingerprint);
  await known.set(id, null);
  if (await keys.byFingerprint(fingerprint) != null) await _mark(fs, remembered.turningOff());
}

Future<void> _mark(FileSystem fs, VaultEncryptionMarker marker) async {
  final vault = Vault(fs);
  try {
    await vault.writeEncryptionMarker(marker);
  } finally {
    await vault.close();
  }
}

/// Reads [vault]'s marker before anything else is read and installs its cipher: the
/// encryption of a local vault, or [VaultLocked] when the key isn't in [keys]. [VaultEncryptionChanged]
/// when [known] has something else for vault [id], unless its files can't be changed ([readOnly]).
Future<LocalEncryption> openLocalEncryption(
  Vault vault,
  FileSystem fs,
  VaultKeyStore keys, {
  required KnownEncryption known,
  required String id,
  bool fixed = false,
  bool readOnly = false,
}) async {
  final marker = await Vault.encryptionMarker(fs);
  final before = readOnly ? null : await known.of(id);
  if (before != null && (marker == null || marker.isTurningOff || marker.keyFingerprint != before)) {
    throw VaultEncryptionChanged(known: before, marker: marker);
  }
  if (marker != null) {
    final record = await keys.byFingerprint(marker.keyFingerprint);
    if (record == null) throw VaultLocked(marker);
    await vault.setCipher(GitCryptFileCipher(record.key, encryptsWrites: !marker.isTurningOff));
    if (!marker.isTurningOff && !readOnly) await known.set(id, marker.keyFingerprint);
  }
  return LocalEncryption._(vault, keys, marker, known: known, id: id, fixed: fixed);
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
  LocalEncryption._(
    this.vault,
    this.keys,
    this._marker, {
    required this.known,
    required this.id,
    required this.fixed,
  }) : state = ValueNotifier(
         LocalEncryptionState(_marker == null ? LocalEncryptionPhase.off : LocalEncryptionPhase.on),
       );

  final Vault vault;
  final VaultKeyStore keys;

  /// What this device remembers, for the vault [id].
  final KnownEncryption known;
  final String id;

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
    await known.set(id, record.fingerprint);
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
    // Before the mark changes: stopped in between, the next open finds nothing odd.
    await known.set(id, null);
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
