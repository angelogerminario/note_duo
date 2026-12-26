// A scripted GitBackend for the sync loop's tests: what the policy calls and when, without
// git. Anything a test doesn't script throws.
import 'dart:async';
import 'dart:typed_data';

import 'package:sync/sync.dart';

final class FakeBackend implements GitBackend, LeavesFilesOut {
  FakeBackend([this.folder = '/fake/vault']);

  @override
  final String folder;

  /// What status reports; a commit takes it.
  List<GitChange> worktree = [];

  /// Committed changes the remote doesn't have; a push takes them.
  List<GitChange> committed = [];
  final messages = <String>[];
  GitId? headId, remoteId;

  /// The remote's commit after the next fetch (null: the remote is empty).
  GitId? nextRemote;
  int fetches = 0, pushes = 0, merges = 0;

  /// Thrown by the next fetches/pushes, in order (null entries succeed).
  final fetchErrors = <Exception?>[], pushErrors = <Exception?>[];

  /// While set, fetch waits for it.
  Completer<void>? fetchGate;
  /// Holds an upload part way.
  Completer<void>? pushGate;
  bool ancestor = true;
  String? attributes;
  List<Uint8List> samples = [];
  GitFilter? filter;
  bool closed = false;
  var _ids = 0;

  GitId _newId() => GitId((++_ids).toRadixString(16).padLeft(40, '0'));

  @override
  Future<List<GitChange>> status() async => [...worktree];

  @override
  Future<List<GitChange>> notUploaded() async => [...committed, ...worktree];

  @override
  Future<({GitId id, List<GitChange> changes})?> commitWorkTree(String message, GitAuthor author) async {
    if (worktree.isEmpty) return null;
    final changes = worktree;
    worktree = [];
    committed = [...committed, ...changes];
    messages.add(message);
    if (headId case final head?) _contained.add(head);
    return (id: headId = _newId(), changes: changes);
  }

  @override
  Future<GitId?> head() async => headId;

  @override
  Future<GitId?> remoteHead() async => remoteId;

  @override
  Future<GitId?> fetch({GitCredentials? credentials, int? depth, GitProgressCallback? progress}) async {
    fetches++;
    await fetchGate?.future;
    final error = fetchErrors.isEmpty ? null : fetchErrors.removeAt(0);
    if (error != null) throw error;
    progress?.call(const GitProgress(GitPhase.downloading, completed: 10));
    return remoteId = nextRemote ?? remoteId;
  }

  @override
  Future<bool> isAncestor(GitId ancestor, GitId descendant) async => this.ancestor;

  /// The remote moved on: "merging" makes HEAD a new commit holding both.
  @override
  Future<PendingCheckout?> prepareMerge(GitId theirs,
      {required GitContentMerger merger,
      required ConflictCopyName copyName,
      required GitAuthor author,
      required String message}) async {
    if (theirs == headId || _contained.contains(theirs)) return null;
    merges++;
    messages.add(message);
    return PendingCheckout(CheckoutKind.merge, _newId(), headId, const [], const []);
  }

  final _contained = <GitId>{};

  /// Another device pushed.
  void remoteMoves() => nextRemote = _newId();

  @override
  Future<List<MergeEvent>> completeCheckout(PendingCheckout pending,
      {Set<String> skip = const {},
      required GitContentMerger merger,
      required ConflictCopyName copyName}) async {
    _contained.addAll([?headId, ?remoteId]);
    headId = pending.target;
    return const [];
  }

  @override
  Future<void> push({GitCredentials? credentials, bool force = false, GitProgressCallback? progress}) async {
    pushes++;
    final error = pushErrors.isEmpty ? null : pushErrors.removeAt(0);
    if (error != null) throw error;
    progress?.call(const GitProgress(GitPhase.uploading, completed: 30, total: 40));
    await pushGate?.future;
    remoteId = headId;
    committed = [];
    nextRemote = null;
  }

  /// The files [leaveOutTooBig] took out of the commits that wait.
  List<String> big = [];
  @override
  Future<List<String>> tooBig() async => big;
  @override
  Future<List<String>> leftOut() async => const [];
  @override
  Future<void> leaveOutTooBig(String message, GitAuthor author, {required String backupName}) async {
    messages.add(message);
    big = ['Long one.mov'];
    headId = _newId();
  }

  @override
  Future<bool> recoverInterruptedCheckout({required GitContentMerger merger, required ConflictCopyName copyName}) async =>
      false;

  @override
  Future<String?> committedAttributes() async => attributes;

  @override
  Future<List<Uint8List>> storedSamples({int limit = 3}) async => samples;

  @override
  Future<void> setFilter(GitFilter? filter) async => this.filter = filter;

  @override
  Future<void> acceptEncryptionRules() async {}

  @override
  Future<void> restoreEncryptionRules() async {}

  @override
  Future<bool> needsCloneCheckout() async => false;

  @override
  Future<CommitSummary> commitSummary(GitId id) async => CommitSummary(
      id: id, summary: 's', message: 's', date: DateTime(2026), authorName: 'Mac', device: 'Mac', parentCount: 1);

  @override
  Future<int> unpushedCount() async => headId == null || headId == remoteId ? 0 : 1;

  @override
  Future<List<CommitSummary>> recentCommits({int limit = 30}) async => const [];

  @override
  Future<bool> isShallow() async => false;

  @override
  Future<void> close() async => closed = true;

  @override
  Object? noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

final class FakeNetwork implements NetworkMonitor {
  @override
  NetworkPath current = const NetworkPath();
  final _changes = StreamController<NetworkPath>.broadcast(sync: true);

  void set(NetworkPath path) {
    current = path;
    _changes.add(path);
  }

  @override
  Stream<NetworkPath> get changes => _changes.stream;
}

final class FakeAccounts implements SyncAccounts {
  FakeAccounts(this.tokens);
  final Map<String, String> tokens;
  final working = <String>[], failed = <String>[];

  @override
  Future<GitCredentials?> credentials(String accountId) async {
    final token = tokens[accountId];
    return token == null ? null : GitCredentials(username: 'me', token: token);
  }

  @override
  void markWorking(String accountId) => working.add(accountId);
  @override
  void markFailed(String accountId) => failed.add(accountId);
}
