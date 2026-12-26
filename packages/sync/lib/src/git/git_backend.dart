// What the sync policy needs from git. Asynchronous throughout, so an implementation can run its
// work in another isolate; the policy's tests use a fake. Paths are vault-relative with `/`; path
// comparisons (skip sets, lookups) use the NFC form. Failures are
// [GitException]s (plus dart:io's FileSystemException for local I/O).
import 'dart:typed_data';

import 'git_types.dart';

/// Opens, creates and clones working copies; asks remotes what they have.
abstract interface class GitEngine {
  /// Whether [folder] itself holds a git working copy (`.git/HEAD`; parents don't count).
  bool exists(String folder);

  /// Opens the working copy in [folder]. Throws `GitNotARepository`.
  Future<GitBackend> open(String folder);

  /// `git init` in [folder] (created if needed), HEAD on [branch] (unborn).
  Future<GitBackend> create(String folder, {String branch = 'main'});

  /// Clones [url] into [folder] (missing or empty): one branch ([branch], else the remote's
  /// default). Throws `GitFilterUnavailable` after downloading when the files need a filter
  /// that wasn't passed (an encrypted vault, key unknown): the repository stays, [open] it,
  /// install the filter, then [GitBackend.finishClone]. Any other failure leaves nothing.
  Future<GitBackend> clone(
    String folder, {
    required String url,
    String? branch,
    GitCredentials? credentials,
    int? depth,
    GitFilter? filter,
    GitProgressCallback? progress,
  });

  /// The remote's branches and default branch (one small request).
  Future<RemoteRefs> listRemote(String url, {GitCredentials? credentials});
}

/// One working copy: the vault folder and its `.git`.
abstract interface class GitBackend {
  String get folder;

  /// The branch HEAD is on ("main").
  Future<String> branch();
  Future<GitId?> head();

  /// Where the remote branch was when we last talked to it.
  Future<GitId?> remoteHead();
  Future<bool> isShallow();

  /// A clone that was downloaded but whose files were never written (no key yet).
  Future<bool> needsCloneCheckout();

  /// Points `origin` at [url] and HEAD's upstream at [branch].
  Future<void> setRemote(String url, {required String branch});

  /// Installs the clean/smudge filter (git-crypt); null removes it.
  Future<void> setFilter(GitFilter? filter);
  Future<String?> filterIdentity();

  /// Agrees to the encryption rules in the folder, also where they encrypt less than before
  /// (`GitEncryptionLost`).
  Future<void> acceptEncryptionRules();

  /// Puts back the rules agreed to before.
  Future<void> restoreEncryptionRules();

  /// Files that differ from the last commit.
  Future<List<GitChange>> status();

  /// Commits on HEAD that the remote doesn't have yet.
  Future<int> unpushedCount();

  /// Files the next upload changes: the folder against the remote branch (every file when the
  /// remote has none), whether or not they were committed since.
  Future<List<GitChange>> notUploaded();

  /// Commits every change in the folder; null when nothing changed.
  Future<({GitId id, List<GitChange> changes})?> commitWorkTree(String message, GitAuthor author);

  /// Replaces the branch with one parentless commit holding the folder as it is (a fresh
  /// history, e.g. after turning on encryption). The old history stays reachable under
  /// `refs/noteduo/<backupName>`. Push with `force: true` afterwards.
  Future<GitId> commitWorkTreeAsNewRoot(String message, GitAuthor author, {required String backupName});

  /// Downloads what the remote branch has that we don't and moves the remote-tracking
  /// branch. Returns the remote branch's commit; null when the remote has no commits yet.
  /// Throws `GitBranchNotFound` when the remote has other branches but not this one.
  Future<GitId?> fetch({GitCredentials? credentials, int? depth, GitProgressCallback? progress});

  /// Uploads HEAD to the remote branch. Throws `GitPushRejectedStale` when the remote moved
  /// on since the last fetch; [force] replaces it anyway (a fresh history).
  Future<void> push({GitCredentials? credentials, bool force = false, GitProgressCallback? progress});

  /// Writes the files of a clone that stopped before checkout (see [GitEngine.clone]).
  Future<void> finishClone({GitProgressCallback? progress});

  /// What merging [theirs] into HEAD would change; null when HEAD already contains it.
  /// Writes the merge commit object and a journal, so a crash before [completeCheckout]
  /// is finished by [recoverInterruptedCheckout].
  Future<PendingCheckout?> prepareMerge(
    GitId theirs, {
    required GitContentMerger merger,
    required ConflictCopyName copyName,
    required GitAuthor author,
    required String message,
  });

  /// Writes the merge result into the folder and moves the branch. Paths in [skip] (NFC)
  /// are written by the app itself (open notes, merged in memory). Files edited since the
  /// last commit are merged with the incoming version, never overwritten.
  Future<List<MergeEvent>> completeCheckout(
    PendingCheckout pending, {
    Set<String> skip = const {},
    required GitContentMerger merger,
    required ConflictCopyName copyName,
  });

  /// Finishes a checkout a crash interrupted. Returns whether there was one.
  Future<bool> recoverInterruptedCheckout({required GitContentMerger merger, required ConflictCopyName copyName});

  /// Makes the folder and branch exactly [target]: local changes are discarded (the caller
  /// backs them up first). Ignored files are left alone.
  Future<void> hardReset(GitId target);

  /// Files that differ between two commits.
  Future<List<GitCheckoutChange>> changes(GitId? from, GitId to);

  /// Whether [ancestor] is in the history of [descendant] (false when we don't have it).
  Future<bool> isAncestor(GitId ancestor, GitId descendant);

  /// Keeps a commit reachable under `refs/noteduo/<name>` (backups before a reset).
  Future<void> saveBackupRef(String name, GitId id);

  /// A blob as it appears in the folder (smudged: decrypted for git-crypt).
  Future<Uint8List> blob(GitId id);

  /// A blob exactly as stored (encrypted for git-crypt): to test a key against.
  Future<Uint8List> storedBlob(GitId id);
  Future<CommitSummary> commitSummary(GitId id);

  /// Newest commits on HEAD.
  Future<List<CommitSummary>> recentCommits({int limit = 30});

  /// Versions of the file at [path], newest first (following renames).
  Future<List<FileVersion>> versions(String path, {int limit = 200});

  /// Files deleted in recent history that don't exist at HEAD, newest first.
  Future<List<DeletedFile>> deletedFiles();

  /// The content of [path] at the last commit.
  Future<Uint8List?> committedContent(String path);

  /// The root .gitattributes of the remote branch (or HEAD).
  Future<String?> committedAttributes();

  /// A few blobs of the remote branch (or HEAD) exactly as stored, smallest first, without
  /// .gitattributes/.gitignore: to detect encryption and test a key.
  Future<List<Uint8List>> storedSamples({int limit = 3});

  Future<void> close();
}

/// A backend that can tell which of the vault's files the disk can't hold or the remote can't
/// take (git_dart's, here and in a worker isolate).
abstract interface class LeavesFilesOut {
  /// The committed files that are not in the folder because this disk can't hold their names: one
  /// Windows refuses (`What?.md`), or one that differs from another only in its capitals. They
  /// stay in the repository as they are.
  Future<List<String>> leftOut();

  /// The files too big for the remote (over 100 MB on GitHub), as of the last look at the folder:
  /// they are not committed, as a commit with one could never be uploaded.
  Future<List<String>> tooBig();

  /// Commits that wait with a file too big for the remote (made before it was known) become one
  /// without it. The file stays in the folder; the old commits under `refs/noteduo/<backupName>`.
  Future<void> leaveOutTooBig(String message, GitAuthor author, {required String backupName});
}
