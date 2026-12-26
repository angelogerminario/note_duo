// What the sync UI shows: one immutable SyncState, problems and notices as typed values. Words are
// the app's job.
import '../git/git_errors.dart';
import '../git/git_types.dart';
import 'sync_settings.dart';

enum SyncPhase {
  idle,
  committing,
  checking,

  downloading,
  merging,
  uploading;

  bool get isBusy => this != idle;
}

/// Why sync isn't working right now, in terms the UI can explain and act on.
sealed class SyncProblem {
  const SyncProblem();

  /// Sync resumes on its own (no action needed).
  bool get isTemporary => false;

  /// Only the user can fix it: scheduled checks stop asking the server until then.
  bool get isBlockedOnUser => false;

  /// Problems are equal when they say the same (subclasses spell their fields out).
  @override
  bool operator ==(Object other) => other is SyncProblem && other.toString() == toString();
  @override
  int get hashCode => toString().hashCode;
}

final class SyncOffline extends SyncProblem {
  const SyncOffline();
  @override
  bool get isTemporary => true;
  @override
  String toString() => 'SyncOffline';
}

/// Sync on cellular is off and there's no Wi-Fi.
final class SyncWaitingForWifi extends SyncProblem {
  const SyncWaitingForWifi();
  @override
  bool get isTemporary => true;
  @override
  String toString() => 'SyncWaitingForWifi';
}

/// No token: changes come in, but this device's changes stay here until one is added.
final class SyncReadOnly extends SyncProblem {
  const SyncReadOnly();
  @override
  bool get isTemporary => true;
  @override
  String toString() => 'SyncReadOnly';
}

/// Retrying at [until] (the server's Retry-After, else the backoff).
final class SyncRateLimited extends SyncProblem {
  const SyncRateLimited(this.until);
  final DateTime until;
  @override
  bool get isTemporary => true;
  @override
  String toString() => 'SyncRateLimited($until)';
}

/// A server error or a failed connection ([cause]): retrying at [retryAt]. [upload]: it was
/// sending this device's changes (what others changed is here).
final class SyncServerTrouble extends SyncProblem {
  const SyncServerTrouble(this.cause, this.retryAt, {this.upload = false});
  final GitException cause;
  final DateTime retryAt;
  final bool upload;
  @override
  bool get isTemporary => true;
  @override
  String toString() => 'SyncServerTrouble($cause, $retryAt${upload ? ', upload' : ''})';
}

/// The host refused the token (wrong, revoked or expired).
final class SyncAuthFailed extends SyncProblem {
  const SyncAuthFailed();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncAuthFailed';
}

/// The vault names an account whose token isn't on this device.
final class SyncNoAccount extends SyncProblem {
  const SyncNoAccount();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncNoAccount';
}

/// The token can't write (a read-only token, or no access to this repository).
final class SyncForbidden extends SyncProblem {
  const SyncForbidden();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncForbidden';
}

final class SyncRepositoryNotFound extends SyncProblem {
  const SyncRepositoryNotFound();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncRepositoryNotFound';
}

final class SyncBranchNotFound extends SyncProblem {
  const SyncBranchNotFound(this.branch);
  final String branch;
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncBranchNotFound($branch)';
}

/// The remote's history was rewritten (a force push): our last known commit is gone. The
/// user picks `mergeRewrittenRemote()` or `resetToRemote()`.
final class SyncRemoteRewritten extends SyncProblem {
  const SyncRemoteRewritten();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncRemoteRewritten';
}

/// The vault is encrypted and this device doesn't have its key yet.
final class SyncEncryptionLocked extends SyncProblem {
  const SyncEncryptionLocked();
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncEncryptionLocked';
}

/// The vault's encryption rules changed and [path] would be stored readable. The user picks
/// `keepEncryption()` or `allowUnencrypted()`.
final class SyncEncryptionLost extends SyncProblem {
  const SyncEncryptionLost(this.path);
  final String path;
  @override
  bool get isBlockedOnUser => true;
  @override
  String toString() => 'SyncEncryptionLost($path)';
}

/// The server refused the upload (a protected branch, a hook).
final class SyncPushRefused extends SyncProblem {
  const SyncPushRefused(this.reason);
  final String reason;
  @override
  String toString() => 'SyncPushRefused($reason)';
}

/// [path] couldn't be decrypted with this vault's key.
final class SyncDecryptFailed extends SyncProblem {
  const SyncDecryptFailed(this.path);
  final String path;
  @override
  String toString() => 'SyncDecryptFailed($path)';
}

/// Changes couldn't be committed.
final class SyncCommitFailed extends SyncProblem {
  const SyncCommitFailed(this.error);
  final Object error;
  @override
  String toString() => 'SyncCommitFailed($error)';
}

/// Anything else.
final class SyncFailed extends SyncProblem {
  const SyncFailed(this.error);
  final Object error;
  @override
  String toString() => 'SyncFailed($error)';
}

/// Something sync did that the user should hear about; dismissed by [id].
sealed class SyncNotice {
  const SyncNotice(this.id, this.date);
  final int id;
  final DateTime date;
}

/// Another device deleted [path], but it was edited here: kept.
final class KeptEditedNotice extends SyncNotice {
  const KeptEditedNotice(super.id, super.date, {required this.path, required this.device});
  final String path, device;
  @override
  String toString() => 'kept $path (deleted on $device)';
}

/// This device deleted [path], another one edited it: it's back.
final class RestoredFileNotice extends SyncNotice {
  const RestoredFileNotice(super.id, super.date, {required this.path, required this.device});
  final String path, device;
  @override
  String toString() => 'restored $path (edited on $device)';
}

/// Both edited the same words: this device's text stayed, theirs is at [copy].
final class ConflictNotice extends SyncNotice {
  const ConflictNotice(super.id, super.date, {required this.path, required this.copy, required this.device});
  final String path, copy, device;
  @override
  String toString() => 'conflict $path → $copy ($device)';
}

/// Another device renamed a note; [count] links to the old name here were updated.
final class LinksUpdatedNotice extends SyncNotice {
  const LinksUpdatedNotice(super.id, super.date, {required this.from, required this.to, required this.count});
  final String from, to;
  final int count;
  @override
  String toString() => 'links $from → $to ($count)';
}

/// Files stored with Git LFS arrived as small pointer files.
final class LargeFileStorageNotice extends SyncNotice {
  const LargeFileStorageNotice(super.id, super.date, {required this.paths});
  final List<String> paths;
  @override
  String toString() => 'LFS $paths';
}

/// A conflict copy in the vault and the note it belongs to.
final class ConflictItem {
  const ConflictItem({required this.copyPath, required this.notePath, required this.device, required this.date});
  final String copyPath, notePath, device;

  /// As written in the copy's name.
  final String date;

  @override
  bool operator ==(Object other) => other is ConflictItem && other.copyPath == copyPath && other.notePath == notePath;
  @override
  int get hashCode => Object.hash(copyPath, notePath);
  @override
  String toString() => 'ConflictItem($copyPath → $notePath)';
}

/// Everything the sync UI shows, as of one moment.
final class SyncState {
  const SyncState({
    required this.settings,
    this.phase = SyncPhase.idle,
    this.progress,
    this.problem,
    this.lastSync,
    this.nextCheck,
    this.unpushedCount = 0,
    this.pendingChanges = const [],
    this.notices = const [],
    this.conflicts = const [],
    this.recentCommits = const [],
    this.isShallow = false,
    this.isEncrypted = false,
    this.leftOut = const [],
    this.tooBig = const [],
  });

  final GitVaultSettings settings;
  final SyncPhase phase;

  /// How far the download or the upload is, while one runs and has told.
  final GitProgress? progress;
  final SyncProblem? problem;
  final DateTime? lastSync;
  final DateTime? nextCheck;

  /// Commits not uploaded yet.
  final int unpushedCount;

  /// Files the next upload changes, committed or not (the folder against the remote branch);
  /// refreshed a moment after edits stop and after each cycle.
  final List<GitChange> pendingChanges;
  final List<SyncNotice> notices;
  final List<ConflictItem> conflicts;
  final List<CommitSummary> recentCommits;
  final bool isShallow;

  /// The vault's files go through git-crypt (`.gitattributes` says so).
  final bool isEncrypted;

  /// The vault's files this device's disk can't hold (`LeavesFilesOut`): in the repository, not here.
  final List<String> leftOut;

  /// The vault's files too big for the remote (`LeavesFilesOut`): here, not in the repository.
  final List<String> tooBig;
}
