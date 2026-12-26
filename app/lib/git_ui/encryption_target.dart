import 'package:flutter/foundation.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:sync/sync.dart' show EncryptionHistory;

import '../services/services.dart';

/// What the Encryption page and the turn-on flow work on: a git vault's sync, plain on this device
/// and encrypted in the repository, or a local vault's files, encrypted in the folder.
sealed class EncryptionTarget {
  const EncryptionTarget();

  bool get isGit;

  /// The key in use (null when off, or not on this device).
  Future<VaultKeyRecord?> key();

  /// [history] is a git vault's choice for its older versions.
  Future<void> turnOn(VaultKeyRecord record, EncryptionHistory history);
  Future<void> turnOff();

  /// A local vault's progress while it encrypts or decrypts every file.
  ValueListenable<LocalEncryptionState>? get progress => null;
}

final class GitEncryptionTarget extends EncryptionTarget {
  const GitEncryptionTarget(this.sync);

  final VaultSync sync;

  @override
  bool get isGit => true;

  @override
  Future<VaultKeyRecord?> key() => sync.encryptionKey();

  @override
  Future<void> turnOn(VaultKeyRecord record, EncryptionHistory history) =>
      sync.turnOnEncryption(record, history: history);

  @override
  Future<void> turnOff() => sync.turnOffEncryption();
}

final class LocalEncryptionTarget extends EncryptionTarget {
  const LocalEncryptionTarget(this.encryption);

  final LocalEncryption encryption;

  @override
  bool get isGit => false;

  @override
  Future<VaultKeyRecord?> key() => encryption.keyRecord();

  @override
  Future<void> turnOn(VaultKeyRecord record, EncryptionHistory history) => encryption.turnOn(record);

  @override
  Future<void> turnOff() => encryption.turnOff();

  @override
  ValueListenable<LocalEncryptionState> get progress => encryption.state;
}
