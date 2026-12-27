import 'package:flutter/widgets.dart' show IconData;
import 'package:sync/sync.dart';

import '../design/design.dart';
import 'git_words.dart';

// Plain words for the sync's state, problems and notices.

/// How many changes wait to be uploaded: the files the next upload changes, saved to the
/// history or not; saved changes that changed no file in the end
/// count as themselves.
int waitingCount(SyncState s) => s.pendingChanges.isNotEmpty ? s.pendingChanges.length : s.unpushedCount;

/// The panel's header and the status button's label; [amount]: with how much is down or up.
String syncStatusLine(SyncState s, DateTime now, {bool signedIn = false, bool amount = true}) {
  if (s.progress case final progress? when s.phase.isBusy) return gitProgressLabel(progress, amount: amount);
  switch (s.phase) {
    case SyncPhase.committing:
      return 'Saving changes…';
    case SyncPhase.checking:
      return 'Checking for changes…';
    case SyncPhase.downloading:
      return 'Downloading…';
    case SyncPhase.merging:
      return 'Merging…';
    case SyncPhase.uploading:
      return 'Uploading…';
    case SyncPhase.idle:
  }
  if (s.problem case final problem?) return syncProblemTitle(problem, now, signedIn: signedIn);
  final n = waitingCount(s);
  if (n > 0) return '$n ${n == 1 ? 'change' : 'changes'} not uploaded';
  if (s.lastSync case final last?) return 'Synced ${relativeTime(last, now)}';
  return 'Not synced yet';
}

IconData syncIcon(SyncState s) {
  if (s.phase.isBusy) return AppIcons.sync;
  if (s.conflicts.isNotEmpty) return FLucideIcons.fileWarning;
  final waiting = s.unpushedCount > 0 || s.pendingChanges.isNotEmpty;
  return switch (s.problem) {
    SyncReadOnly() => s.unpushedCount > 0 ? FLucideIcons.circleArrowUp : FLucideIcons.circleCheck,
    SyncWaitingForWifi() => FLucideIcons.wifiOff,
    final p? => p.isTemporary ? FLucideIcons.cloudOff : AppIcons.warning,
    null => waiting ? FLucideIcons.circleArrowUp : FLucideIcons.circleCheck,
  };
}

/// Conflicts, or a problem only the user can fix: the sidebar shows a row for it.
bool syncNeedsAttention(SyncState s) => s.conflicts.isNotEmpty || !(s.problem?.isTemporary ?? true);

/// [signedIn]: the vault's account signed in with GitHub (no token to talk about).
String syncProblemTitle(SyncProblem p, DateTime now, {bool signedIn = false}) => switch (p) {
  SyncOffline() => 'Offline. Changes will sync later.',
  SyncWaitingForWifi() => 'Waiting for Wi-Fi',
  SyncAuthFailed() => signedIn ? 'GitHub ended the connection' : 'The token was refused',
  SyncNoAccount() => 'No account for this repository on this device',
  SyncReadOnly() => 'Read-only. Add an account to upload changes.',
  SyncForbidden() =>
    signedIn ? 'Note Duo can’t write to this repository' : 'The token can’t write to this repository',
  SyncRepositoryNotFound() => 'Repository not found',
  SyncBranchNotFound(:final branch) => 'Branch “$branch” not found',
  SyncRateLimited(:final until) => 'Server busy. Retrying ${syncTimeFromNow(until, now)}.',
  SyncServerTrouble(:final retryAt, upload: true) =>
    'The upload was interrupted. Retrying ${syncTimeFromNow(retryAt, now)}.',
  SyncServerTrouble(:final retryAt) => 'Can’t reach the server. Retrying ${syncTimeFromNow(retryAt, now)}.',
  SyncRemoteRewritten() => 'The repository’s history was rewritten',
  SyncEncryptionLocked() => 'Encrypted. This device needs the vault’s key.',
  SyncEncryptionLost() => 'Notes would no longer be encrypted',
  SyncPushRefused() => 'The repository refused the upload',
  SyncDecryptFailed(:final path) => '“${noteName(path)}” couldn’t be decrypted',
  SyncCommitFailed() => 'Changes couldn’t be saved to the history',
  SyncFailed(:final error) => describeGitError(error),
};

/// [gitHubApp]: the sign-in is a GitHub App's, which reaches only the repositories it's
/// installed on (an OAuth App's reaches all of the account's).
String? syncProblemExplanation(SyncProblem p, {bool signedIn = false, bool gitHubApp = false}) => switch (p) {
  SyncAuthFailed() when signedIn =>
    'It expired or was revoked. Your notes are safe here. Sync resumes when you connect '
        'GitHub again.',
  SyncAuthFailed() =>
    'It expired or was revoked. Your notes are safe here. Sync resumes when you add a new '
        'one.',
  SyncNoAccount() => 'Connect GitHub or add a token. Your notes are safe here.',
  SyncReadOnly() =>
    'You still get changes from the repository. Your own changes are saved here, and upload '
        'once you add an account that can write to it.',
  SyncForbidden() when signedIn && gitHubApp => 'Install Note Duo’s GitHub App on this repository.',
  SyncForbidden() when signedIn =>
    'This GitHub account can’t write to this repository. Ask its owner for write access. An '
        'organization may need to approve Note Duo first.',
  SyncForbidden() => 'Give the token “Contents: Read and write” access to this repository.',
  SyncRepositoryNotFound() =>
    'Check the address, and that the account can open this repository. Private repositories '
        'need an account.',
  SyncRemoteRewritten() =>
    'Someone force-pushed. Reset to the remote to take its version (your files are backed up first), '
        'or merge anyway to keep both histories.',
  SyncEncryptionLost(:final path) =>
    'The vault’s encryption rules changed, and “${noteName(path)}” would be uploaded readable. Sync waits until you choose.',
  SyncEncryptionLocked() => 'Enter the recovery phrase or import the key file.',
  SyncServerTrouble(:final cause, upload: true) =>
    '${describeGitError(cause)}\nYour changes are safe here. The next try continues where '
        'this one stopped.',
  SyncServerTrouble(:final cause) => describeGitError(cause),
  SyncPushRefused(:final reason) => reason,
  SyncCommitFailed(:final error) => describeGitError(error),
  _ => null,
};

/// "in a moment", "in 5 minutes", "in 2 hours".
String syncTimeFromNow(DateTime at, DateTime now) {
  final d = at.difference(now);
  if (d.inSeconds < 60) return 'in a moment';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} ${d.inMinutes == 1 ? 'minute' : 'minutes'}';
  return 'in ${d.inHours} ${d.inHours == 1 ? 'hour' : 'hours'}';
}

String syncNoticeText(SyncNotice n) => switch (n) {
  KeptEditedNotice(:final path, :final device) =>
    '“${noteName(path)}” was deleted on $device, but you edited it here, so it was kept.',
  RestoredFileNotice(:final path, :final device) =>
    '“${noteName(path)}” was edited on $device after you deleted it here, so it’s back.',
  ConflictNotice(:final path, :final device) =>
    '“${noteName(path)}” was changed in the same place here and on $device. Your version was '
        'kept and theirs was saved as a copy.',
  LinksUpdatedNotice(:final from, :final to, :final count) =>
    '“${noteName(from)}” was renamed to “${noteName(to)}” on another device. $count '
        '${count == 1 ? 'link' : 'links'} here were updated.',
  LargeFileStorageNotice(:final paths) =>
    '${paths.length} files use Git LFS, which Note Duo can’t download. They appear as small '
        'placeholder files.',
};

IconData syncNoticeIcon(SyncNotice n) => switch (n) {
  KeptEditedNotice() || RestoredFileNotice() => FLucideIcons.undo2,
  ConflictNotice() => FLucideIcons.fileWarning,
  LinksUpdatedNotice() => FLucideIcons.link,
  LargeFileStorageNotice() => FLucideIcons.hardDriveDownload,
};

/// A device's picture, from the name it signs its changes with.
IconData deviceIcon(String device) {
  final name = device.toLowerCase();
  if (name.contains('phone')) return FLucideIcons.smartphone;
  if (name.contains('ipad') || name.contains('tablet')) return FLucideIcons.tablet;
  return FLucideIcons.laptop;
}

/// "octo/notes · main"
String remoteLabel(GitVaultSettings s) =>
    '${GitRemoteAddress.tryParse(s.remoteUrl)?.displayName ?? s.remoteUrl} · ${s.branch}';

/// A file's name without folder or extension.
String noteName(String path) {
  final name = path.split('/').last;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}
