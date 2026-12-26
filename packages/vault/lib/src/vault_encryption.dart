// Encrypted local vaults (ENCRYPTION.md "Local vaults"): every file on disk is encrypted (names stay readable);
// the app sees plaintext because `Vault` decrypts on read and encrypts on write. The cipher itself
// (git-crypt's format) lives elsewhere: this package only knows the interface.
//
// Rules:
// - Reading data the cipher doesn't recognise returns it unchanged, so a vault halfway through
//   turning encryption on or off still reads, and files other apps drop in show.
// - `.noteduo/encryption.json` (the marker saying which key) is never encrypted.
// - `Vault.convertAllFiles` is idempotent: run it again after a crash and it finishes the job.
import 'dart:convert';
import 'dart:typed_data';

import 'vault_path.dart';

/// Encrypts files on their way to disk and decrypts them on their way back. Sent to worker
/// isolates for big files: implementations hold plain data (the key's bytes).
abstract interface class VaultFileCipher {
  Uint8List encrypt(Uint8List data);

  /// Must return data it doesn't recognise unchanged.
  Uint8List decrypt(Uint8List data);

  /// Whether these first bytes of a file show it's encrypted.
  bool isEncrypted(Uint8List header);

  /// How many leading bytes [isEncrypted] needs.
  int get headerLength;
}

/// Which key encrypts a local vault: `.noteduo/encryption.json`, plain JSON, in the shape an
/// earlier version of Note Duo wrote (`format`, `keyFingerprint`, `state`).
final class VaultEncryptionMarker {
  const VaultEncryptionMarker({this.format = 'git-crypt', required this.keyFingerprint, this.state = 'on'});

  static const fileName = 'encryption';
  static final path = VaultPath('.noteduo/encryption.json');

  final String format;

  /// The key's fingerprint (reveals nothing about the key).
  final String keyFingerprint;

  /// "on" (encrypting or encrypted) or "off" (decrypting; the marker goes when done).
  final String state;

  bool get isTurningOff => state == 'off';

  VaultEncryptionMarker turningOff() =>
      VaultEncryptionMarker(format: format, keyFingerprint: keyFingerprint, state: 'off');

  Map<String, Object?> toJson() => {'format': format, 'keyFingerprint': keyFingerprint, 'state': state};

  /// Null when [bytes] aren't a marker.
  static VaultEncryptionMarker? decode(Uint8List bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes));
      if (json case {'keyFingerprint': final String fingerprint}) {
        return VaultEncryptionMarker(
          format: json['format'] as String? ?? 'git-crypt',
          keyFingerprint: fingerprint,
          state: json['state'] as String? ?? 'on',
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is VaultEncryptionMarker &&
      other.format == format &&
      other.keyFingerprint == keyFingerprint &&
      other.state == state;

  @override
  int get hashCode => Object.hash(format, keyFingerprint, state);
}

/// How far a conversion has come.
typedef VaultConversionProgress = void Function(int done, int total);
