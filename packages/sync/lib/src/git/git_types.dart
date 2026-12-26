// The values the sync policy exchanges with a git backend. Plain data, so a backend can live in
// another isolate.
import 'dart:typed_data';

import '../merge/text_merge.dart' show MergeSide;

/// A git object id: 40 lowercase hex digits.
extension type const GitId(String hex) {
  String get short => hex.substring(0, 7);
}

/// Who makes a commit; the time is taken when the commit is made.
final class GitAuthor {
  const GitAuthor(this.name, this.email);
  final String name;
  final String email;
}

/// Token-based HTTPS credentials, sent as Basic auth (what git hosts expect for personal
/// access tokens).
final class GitCredentials {
  const GitCredentials({required this.username, required this.token});
  final String username;
  final String token;

  /// Never shows the token.
  @override
  String toString() => 'GitCredentials($username, …)';
}

enum GitChangeKind { added, modified, deleted }

/// A file that differs from the last commit.
final class GitChange {
  const GitChange(this.path, this.kind);
  final String path;
  final GitChangeKind kind;

  @override
  bool operator ==(Object other) => other is GitChange && other.path == path && other.kind == kind;
  @override
  int get hashCode => Object.hash(path, kind);
  @override
  String toString() => '${kind.name} $path';
}

enum GitFileMode {
  file,
  executable,
  symlink,
  submodule;

  /// A blob that is checked out as a regular file.
  bool get isFile => this == file || this == executable;
}

/// One file of a commit: its path as stored (not normalized), mode and blob.
final class GitEntry {
  const GitEntry(this.path, this.mode, this.id);
  final String path;
  final GitFileMode mode;
  final GitId id;

  @override
  bool operator ==(Object other) =>
      other is GitEntry && other.path == path && other.mode == mode && other.id == id;
  @override
  int get hashCode => Object.hash(path, mode, id);
  @override
  String toString() => '$path@${id.short}';
}

/// A file a checkout changes: [before] null = added, [after] null = deleted.
final class GitCheckoutChange {
  const GitCheckoutChange(this.path, this.before, this.after);
  final String path;
  final GitEntry? before;
  final GitEntry? after;

  @override
  bool operator ==(Object other) =>
      other is GitCheckoutChange && other.path == path && other.before == before && other.after == after;
  @override
  int get hashCode => Object.hash(path, before, after);
  @override
  String toString() => '${before == null ? 'A' : after == null ? 'D' : 'M'} $path';
}

enum CheckoutKind { fastForward, merge }

/// A merge computed and committed (as an object) but not yet written into the folder.
final class PendingCheckout {
  const PendingCheckout(this.kind, this.target, this.from, this.changes, this.events);
  final CheckoutKind kind;
  final GitId target;

  /// HEAD when the merge was prepared.
  final GitId? from;
  final List<GitCheckoutChange> changes;

  /// What the tree merge did (renames followed, edits kept over deletes, conflict copies).
  final List<MergeEvent> events;
}

/// One commit, summarized for lists.
final class CommitSummary {
  const CommitSummary({
    required this.id,
    required this.summary,
    required this.message,
    required this.date,
    required this.authorName,
    required this.device,
    required this.parentCount,
  });
  final GitId id;

  /// The message's first line.
  final String summary;
  final String message;

  /// The committer's date.
  final DateTime date;
  final String authorName;

  /// The `Device:` trailer Note Duo writes ("iPhone"), when present.
  final String? device;
  final int parentCount;

  @override
  String toString() => '${id.short} $summary';
}

/// A version of one file. [path] is its name at that commit (history follows renames).
final class FileVersion {
  const FileVersion(this.commit, this.blob, this.path);
  final CommitSummary commit;
  final GitId blob;
  final String path;
}

/// A file that exists in history but not any more.
final class DeletedFile {
  const DeletedFile(this.path, this.deletedIn, this.blob);
  final String path;

  /// The commit that deleted it.
  final CommitSummary deletedIn;

  /// Its last content.
  final GitId blob;
}

enum GitPhase { connecting, downloading, indexing, writingFiles, uploading }

/// How far a download or an upload is.
final class GitProgress {
  const GitProgress(this.phase, {this.completed = 0, this.total, double? fraction}) : _fraction = fraction;
  final GitPhase phase;

  /// Bytes while downloading and uploading; files while writing files.
  final int completed;

  /// Of how many; null for a download (no server says how many bytes come).
  final int? total;
  final double? _fraction;

  /// The share done, from 0 to 1; null while unknown. A download's is the share of its objects.
  double? get fraction => switch (total) {
        final total? when total > 0 => (completed / total).clamp(0, 1).toDouble(),
        _ => _fraction,
      };

  @override
  bool operator ==(Object other) =>
      other is GitProgress &&
      other.phase == phase &&
      other.completed == completed &&
      other.total == total &&
      other._fraction == _fraction;
  @override
  int get hashCode => Object.hash(phase, completed, total, _fraction);
  @override
  String toString() => '${phase.name} $completed${total == null ? '' : '/$total'}';
}

typedef GitProgressCallback = void Function(GitProgress progress);

/// A remote's branches, from its ref advertisement.
final class RemoteRefs {
  const RemoteRefs(this.refs, {this.headTarget});

  /// `refs/heads/main` → commit (peeled tags skipped).
  final Map<String, GitId> refs;

  /// The ref the remote's HEAD names (`refs/heads/main`), when it said.
  final String? headTarget;

  List<String> get branches => [
        for (final ref in refs.keys)
          if (ref.startsWith('refs/heads/')) ref.substring('refs/heads/'.length),
      ]..sort();

  String? get defaultBranch {
    final target = headTarget;
    if (target == null) return null;
    return target.startsWith('refs/heads/') ? target.substring('refs/heads/'.length) : target;
  }
}

/// What a tree merge did besides merging contents.
sealed class MergeEvent {
  const MergeEvent();
}

/// [path] was deleted on [deletedOn] but edited on the other side: the edit was kept.
final class KeptEditedFile extends MergeEvent {
  const KeptEditedFile(this.path, this.deletedOn);
  final String path;
  final MergeSide deletedOn;

  @override
  bool operator ==(Object other) => other is KeptEditedFile && other.path == path && other.deletedOn == deletedOn;
  @override
  int get hashCode => Object.hash(path, deletedOn);
  @override
  String toString() => 'kept $path (deleted on ${deletedOn.name})';
}

/// Overlapping edits: ours is at [path], theirs at [copyPath].
final class MergeConflict extends MergeEvent {
  const MergeConflict(this.path, this.copyPath);
  final String path;
  final String copyPath;

  @override
  bool operator ==(Object other) => other is MergeConflict && other.path == path && other.copyPath == copyPath;
  @override
  int get hashCode => Object.hash(path, copyPath);
  @override
  String toString() => 'conflict $path → $copyPath';
}

/// [on] renamed [from] to [to].
final class Renamed extends MergeEvent {
  const Renamed(this.from, this.to, this.on);
  final String from;
  final String to;
  final MergeSide on;

  @override
  bool operator ==(Object other) => other is Renamed && other.from == from && other.to == to && other.on == on;
  @override
  int get hashCode => Object.hash(from, to, on);
  @override
  String toString() => 'renamed $from → $to on ${on.name}';
}

sealed class ContentMergeResult {
  const ContentMergeResult();
}

/// Merged without overlaps.
final class ContentMerged extends ContentMergeResult {
  const ContentMerged(this.data);
  final Uint8List data;
}

/// Overlapping changes: [merged] keeps ours where they overlapped; theirs is kept as a
/// conflict copy.
final class ContentConflict extends ContentMergeResult {
  const ContentConflict(this.merged);
  final Uint8List merged;
}

/// Merges one file's contents (file content: decrypted). The app's merger knows notes,
/// canvases and binary files.
abstract interface class GitContentMerger {
  /// [base] is null when both sides added the file independently.
  ContentMergeResult merge(String path, Uint8List? base, Uint8List ours, Uint8List theirs);
}

/// The name of theirs' conflict copy of a path ("Note (conflict, iPad, 2026-11-11 14.32).md").
typedef ConflictCopyName = String Function(String path);

/// A clean/smudge filter (`filter=<name>` in .gitattributes): git-crypt for encrypted vaults.
/// clean: file → blob, for paths whose `filter` attribute is [name]; smudge: blob → file,
/// for every blob read back (data it doesn't recognise must pass through, like
/// `git-crypt smudge`). Both deterministic, and `clean(smudge(blob)) == blob` for blobs clean
/// produced, otherwise every checked-out file would look modified.
abstract interface class GitFilter {
  /// The driver name in .gitattributes ("git-crypt").
  String get name;

  /// Changes whenever clean's output would change (another key): invalidates cached ids.
  String get identity;

  Uint8List clean(Uint8List data);
  Uint8List smudge(Uint8List data);
}
