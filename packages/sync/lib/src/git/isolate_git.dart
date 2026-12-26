// Git off the calling isolate: git_dart is synchronous (hashing, packs, the checkout, the
// git-crypt filter), so the app keeps each working copy in a worker isolate and talks to it
// through the async GitBackend interface (internal PLAN §3.2: the UI isolate never does git).
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'git_backend.dart';
import 'git_dart/git_dart_engine.dart';
import 'git_types.dart';

GitEngine _gitDart() => const GitDartEngine();

/// A [GitEngine] whose working copies each live in a worker isolate ([IsolateGitBackend]);
/// `listRemote` runs in a short-lived one. [make] builds the real engine in the worker (a
/// top-level function or a constructor tear-off: it crosses isolates).
final class IsolateGitEngine implements GitEngine {
  const IsolateGitEngine([this.make = _gitDart]);

  final GitEngine Function() make;

  @override
  bool exists(String folder) => make().exists(folder);

  @override
  Future<GitBackend> open(String folder) => IsolateGitBackend.spawn(make, (engine, _) => engine.open(folder));

  @override
  Future<GitBackend> create(String folder, {String branch = 'main'}) =>
      IsolateGitBackend.spawn(make, (engine, _) => engine.create(folder, branch: branch));

  @override
  Future<GitBackend> clone(
    String folder, {
    required String url,
    String? branch,
    GitCredentials? credentials,
    int? depth,
    GitFilter? filter,
    GitProgressCallback? progress,
  }) => IsolateGitBackend.spawn(
    make,
    (engine, progress) => engine.clone(
      folder,
      url: url,
      branch: branch,
      credentials: credentials,
      depth: depth,
      filter: filter,
      progress: progress,
    ),
    progress: progress,
  );

  @override
  Future<RemoteRefs> listRemote(String url, {GitCredentials? credentials}) {
    final make = this.make;
    return Isolate.run(() => make().listRemote(url, credentials: credentials), debugName: 'git listRemote');
  }
}

/// How a worker gets its working copy: opened, created or cloned with [GitEngine] (progress
/// goes to the caller when it asked for it).
typedef GitOpener = Future<GitBackend> Function(GitEngine engine, GitProgressCallback? progress);

/// One working copy in a worker isolate. Calls are forwarded as they come (the backend
/// interleaves them as it would in the caller's isolate); results, errors and progress come
/// back as copies. [close] closes the working copy and ends the worker.
final class IsolateGitBackend implements GitBackend, LeavesFilesOut {
  IsolateGitBackend._(this.folder, this._commands, this._replies, this._exit);

  /// Starts a worker that builds an engine with [make] and gets its working copy with
  /// [opener]; an error there (a failed clone…) is thrown here and the worker ends.
  static Future<IsolateGitBackend> spawn(
    GitEngine Function() make,
    GitOpener opener, {
    GitProgressCallback? progress,
  }) async {
    final replies = ReceivePort(), exit = ReceivePort();
    final updates = progress == null ? null : _progressPort(progress);
    try {
      await Isolate.spawn(
        _worker,
        (replies.sendPort, make, opener, updates?.sendPort),
        debugName: 'git',
        onExit: exit.sendPort,
        errorsAreFatal: false,
      );
    } on Object {
      replies.close();
      exit.close();
      updates?.close();
      rethrow;
    }
    final events = StreamIterator(replies);
    final started = await events.moveNext();
    updates?.close();
    final first = started ? events.current : null;
    if (first is! (SendPort, String)) {
      replies.close();
      exit.close();
      final (Object error, String stack) = first is (Object, String)
          ? first
          : (StateError('The git worker stopped'), '');
      Error.throwWithStackTrace(error, StackTrace.fromString(stack));
    }
    final backend = IsolateGitBackend._(first.$2, first.$1, replies, exit);
    backend._listen(events);
    return backend;
  }

  @override
  final String folder;
  final SendPort _commands;
  final ReceivePort _replies, _exit;
  final _pending = <int, Completer<Object?>>{};
  final _closed = Completer<void>();
  var _nextId = 0;
  var _closing = false;

  void _listen(StreamIterator<Object?> events) {
    unawaited(() async {
      while (await events.moveNext()) {
        final message = events.current;
        if (message == null) break; // closed
        final (int id, bool ok, Object? value) = message as (int, bool, Object?);
        final pending = _pending.remove(id);
        if (pending == null) continue;
        if (ok) {
          pending.complete(value);
        } else {
          final (Object error, String stack) = value! as (Object, String);
          pending.completeError(error, StackTrace.fromString(stack));
        }
      }
      _shutDown();
    }());
    _exit.listen((_) => _shutDown());
  }

  void _shutDown() {
    if (_closed.isCompleted) return;
    for (final pending in _pending.values) {
      pending.completeError(StateError('The git worker stopped'), StackTrace.current);
    }
    _pending.clear();
    _replies.close();
    _exit.close();
    _closed.complete();
  }

  /// Runs [body] on the worker's backend. It crosses isolates: it captures only sendable
  /// values (the calls below are top-level-safe: they capture their arguments).
  Future<T> _call<T>(Future<T> Function(GitBackend backend) body) {
    if (_closing || _closed.isCompleted) return Future.error(StateError('The repository is closed'));
    final completer = Completer<Object?>();
    final id = _nextId++;
    _pending[id] = completer;
    try {
      _commands.send((id, body));
    } on ArgumentError catch (e, st) {
      _pending.remove(id);
      return Future.error(e, st);
    }
    return completer.future.then((value) => value as T);
  }

  /// [_call] with progress reports from the worker.
  Future<T> _withProgress<T>(
    GitProgressCallback? progress,
    Future<T> Function(GitBackend backend, GitProgressCallback? progress) body,
  ) {
    if (progress == null) return _call((b) => body(b, null));
    final port = _progressPort(progress);
    final send = port.sendPort;
    return _call((b) => body(b, send.send)).whenComplete(port.close);
  }

  @override
  Future<String> branch() => _call((b) => b.branch());
  @override
  Future<GitId?> head() => _call((b) => b.head());
  @override
  Future<GitId?> remoteHead() => _call((b) => b.remoteHead());
  @override
  Future<bool> isShallow() => _call((b) => b.isShallow());
  @override
  Future<bool> needsCloneCheckout() => _call((b) => b.needsCloneCheckout());
  @override
  Future<void> setRemote(String url, {required String branch}) =>
      _call((b) => b.setRemote(url, branch: branch));
  @override
  Future<void> setFilter(GitFilter? filter) => _call((b) => b.setFilter(filter));
  @override
  Future<String?> filterIdentity() => _call((b) => b.filterIdentity());
  @override
  Future<void> acceptEncryptionRules() => _call((b) => b.acceptEncryptionRules());
  @override
  Future<void> restoreEncryptionRules() => _call((b) => b.restoreEncryptionRules());
  @override
  Future<List<GitChange>> status() => _call((b) => b.status());
  @override
  Future<int> unpushedCount() => _call((b) => b.unpushedCount());
  @override
  Future<List<String>> leftOut() =>
      _call((b) async => b is LeavesFilesOut ? await (b as LeavesFilesOut).leftOut() : const []);

  @override
  Future<List<String>> tooBig() =>
      _call((b) async => b is LeavesFilesOut ? await (b as LeavesFilesOut).tooBig() : const []);
  @override
  Future<void> leaveOutTooBig(String message, GitAuthor author, {required String backupName}) => _call((b) async {
    if (b is LeavesFilesOut) {
      await (b as LeavesFilesOut).leaveOutTooBig(message, author, backupName: backupName);
    }
  });

  @override
  Future<List<GitChange>> notUploaded() => _call((b) => b.notUploaded());
  @override
  Future<({GitId id, List<GitChange> changes})?> commitWorkTree(String message, GitAuthor author) =>
      _call((b) => b.commitWorkTree(message, author));
  @override
  Future<GitId> commitWorkTreeAsNewRoot(String message, GitAuthor author, {required String backupName}) =>
      _call((b) => b.commitWorkTreeAsNewRoot(message, author, backupName: backupName));
  @override
  Future<GitId?> fetch({GitCredentials? credentials, int? depth, GitProgressCallback? progress}) =>
      _withProgress(progress, (b, p) => b.fetch(credentials: credentials, depth: depth, progress: p));
  @override
  Future<void> push({GitCredentials? credentials, bool force = false, GitProgressCallback? progress}) =>
      _withProgress(progress, (b, p) => b.push(credentials: credentials, force: force, progress: p));
  @override
  Future<void> finishClone({GitProgressCallback? progress}) =>
      _withProgress(progress, (b, p) => b.finishClone(progress: p));
  @override
  Future<PendingCheckout?> prepareMerge(
    GitId theirs, {
    required GitContentMerger merger,
    required ConflictCopyName copyName,
    required GitAuthor author,
    required String message,
  }) => _call(
    (b) => b.prepareMerge(theirs, merger: merger, copyName: copyName, author: author, message: message),
  );
  @override
  Future<List<MergeEvent>> completeCheckout(
    PendingCheckout pending, {
    Set<String> skip = const {},
    required GitContentMerger merger,
    required ConflictCopyName copyName,
  }) => _call((b) => b.completeCheckout(pending, skip: skip, merger: merger, copyName: copyName));
  @override
  Future<bool> recoverInterruptedCheckout({
    required GitContentMerger merger,
    required ConflictCopyName copyName,
  }) => _call((b) => b.recoverInterruptedCheckout(merger: merger, copyName: copyName));
  @override
  Future<void> hardReset(GitId target) => _call((b) => b.hardReset(target));
  @override
  Future<List<GitCheckoutChange>> changes(GitId? from, GitId to) => _call((b) => b.changes(from, to));
  @override
  Future<bool> isAncestor(GitId ancestor, GitId descendant) =>
      _call((b) => b.isAncestor(ancestor, descendant));
  @override
  Future<void> saveBackupRef(String name, GitId id) => _call((b) => b.saveBackupRef(name, id));
  @override
  Future<Uint8List> blob(GitId id) => _call((b) => b.blob(id));
  @override
  Future<Uint8List> storedBlob(GitId id) => _call((b) => b.storedBlob(id));
  @override
  Future<CommitSummary> commitSummary(GitId id) => _call((b) => b.commitSummary(id));
  @override
  Future<List<CommitSummary>> recentCommits({int limit = 30}) => _call((b) => b.recentCommits(limit: limit));
  @override
  Future<List<FileVersion>> versions(String path, {int limit = 200}) =>
      _call((b) => b.versions(path, limit: limit));
  @override
  Future<List<DeletedFile>> deletedFiles() => _call((b) => b.deletedFiles());
  @override
  Future<Uint8List?> committedContent(String path) => _call((b) => b.committedContent(path));
  @override
  Future<String?> committedAttributes() => _call((b) => b.committedAttributes());
  @override
  Future<List<Uint8List>> storedSamples({int limit = 3}) => _call((b) => b.storedSamples(limit: limit));

  /// Waits for the calls already sent, closes the working copy and ends the worker.
  @override
  Future<void> close() {
    if (!_closing && !_closed.isCompleted) {
      _closing = true;
      _commands.send(null);
    }
    return _closed.future;
  }
}

ReceivePort _progressPort(GitProgressCallback progress) =>
    ReceivePort()..listen((message) => progress(message! as GitProgress));

Future<void> _worker((SendPort, GitEngine Function(), GitOpener, SendPort?) args) async {
  final (replies, make, opener, updates) = args;
  final GitBackend backend;
  try {
    backend = await opener(make(), updates?.send);
  } catch (e, st) {
    _reply(replies, (e, st.toString()));
    return;
  }
  final commands = ReceivePort();
  replies.send((commands.sendPort, backend.folder));
  final running = <Future<void>>{};
  commands.listen((message) async {
    if (message == null) {
      commands.close();
      await Future.wait(running);
      try {
        await backend.close();
      } finally {
        Isolate.exit(replies, null); // even if a call left a port open
      }
    }
    final (int id, Future<Object?> Function(GitBackend) body) =
        message as (int, Future<Object?> Function(GitBackend));
    final call = () async {
      try {
        _reply(replies, (id, true, await body(backend)));
      } catch (e, st) {
        _reply(replies, (id, false, (e, st.toString())));
      }
    }();
    running.add(call);
    await call;
    running.remove(call);
  });
}

/// Sends [message]; a result or error that can't cross isolates goes as a [RemoteError].
void _reply(SendPort port, Object? message) {
  try {
    port.send(message);
  } on ArgumentError catch (e) {
    port.send(switch (message) {
      (final int id, true, _) => (id, false, (RemoteError("Result can't be sent: $e", ''), '')),
      (final int id, false, (final Object error, final String stack)) => (
        id,
        false,
        (RemoteError('$error', stack), stack),
      ),
      (final Object error, final String stack) => (RemoteError('$error', stack), stack),
      _ => throw e,
    });
  }
}
