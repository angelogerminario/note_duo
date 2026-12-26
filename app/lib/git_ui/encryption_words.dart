import 'package:git_crypt/git_crypt.dart';
import 'package:sync/sync.dart' show VaultKeyUntested, WrongVaultKey;

import '../platform/file_dialogs.dart';
import '../platform/system_words.dart';
import '../services/git/vault_keys.dart' show VaultKeyNotKept;
import 'git_words.dart';

// What the encryption screens say.

/// A key that couldn't be used, said plainly; anything else as a git error.
String describeKeyError(Object error) => switch (error) {
  WrongVaultKey() => 'This key doesn’t open this vault.',
  VaultKeyUntested() =>
    'This vault has no encrypted notes yet, so the key can’t be checked. Add a note on the device that turned encryption on and sync it.',
  GitCryptKeyFileException(problem: KeyFileProblem.malformed) => 'That file isn’t a git-crypt key.',
  GitCryptKeyFileException(problem: KeyFileProblem.incompatible) =>
    'That key was made by a newer version of git-crypt.',
  GitCryptKeyFileException(problem: KeyFileProblem.namedKey, :final keyName) =>
    'That’s the git-crypt key “$keyName”. Note Duo only uses a repository’s default key.',
  WrongWordCount() => 'A recovery phrase has 24 words.',
  UnknownWords() => 'Some words aren’t in the word list.',
  BadChecksum() => 'The words don’t form a recovery phrase. Check for a wrong word or the order.',
  VaultKeyNotKept() => 'The key couldn’t be saved on this device.',
  FileDialogUnavailable(:final message) => message,
  _ => describeGitError(error),
};

/// Where the key is kept and how to use it elsewhere (git-crypt on a Mac: a [git] vault's).
String keyFooter(VaultKeyRecord? record, {bool git = true}) => [
  if (SystemWords.here.syncsKeys)
    'The key is saved in iCloud Keychain, so your devices signed in to the same Apple Account open this vault on their own.'
  else
    'The key is saved in ${SystemWords.here.vaultKeyStore}. On another device, enter the recovery phrase or the key file once.',
  if (record != null && record.phrase == null)
    'This key was imported from a key file. That file is its only backup.',
  if (git)
    'On a computer, install git-crypt and run “git-crypt unlock <key file>” in the repository’s folder.',
].join(' ');
