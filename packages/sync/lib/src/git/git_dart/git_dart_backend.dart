// GitBackend on git_dart: one working copy. Synchronous work (hashing, crypto, zlib) runs in
// the calling isolate: the app runs sync in a worker isolate (internal ALTERNATIVES 4).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart' show GitCrypt;
import 'package:git_dart/git_dart.dart' as gd;
import 'package:git_dart/git_dart.dart' hide fetch, push;
import 'package:path/path.dart' as p;

import '../git_backend.dart';
import '../git_errors.dart';
import '../git_types.dart';
import 'checkout.dart';
import 'flat_tree.dart';
import 'history.dart';
import 'http_exchange.dart';
import 'remote_refs.dart';
import 'repo_core.dart';
import 'uploader.dart';

final class GitDartBackend implements GitBackend, LeavesFilesOut {
  GitDartBackend._(this._core, this._http, this._uploader) : _checkout = Checkout(_core);

  /// Opens the working copy in [folder] (its own `.git`, never a parent's).
  /// [refuses]: names the disk can't hold, Windows' by default there (tests give its rule here).
  /// [uploader] and [largest]: how uploads go and what an address takes (tests make both small).
  factory GitDartBackend.open(String path,
      {GitHttpClientFactory? http,
      bool Function(String path)? refuses,
      Uploader Function(RepoCore core, GitHttpClientFactory? http)? uploader,
      int? Function(String url) largest = largestFile}) {
    final folder = p.normalize(p.absolute(path));
    final gitDir = p.join(folder, '.git');
    if (!File(p.join(gitDir, 'HEAD')).existsSync()) throw GitNotARepository(folder);
    final core = RepoCore(Repository.at(gitDir, workTree: folder), folder, refuses: refuses, largest: largest);
    return GitDartBackend._(core, http, (uploader ?? Uploader.new)(core, http));
  }

  final RepoCore _core;
  final Checkout _checkout;
  final Uploader _uploader;
  final GitHttpClientFactory? _http;
  Repository get _git => _core.git;

  /// Runs local work, reporting a missing object as a GitException.
  Future<T> _local<T>(T Function() body) async {
    try {
      return body();
    } on MissingObjectException catch (e) {
      throw GitMissingObject(gid(e.id));
    }
  }

  @override
  String get folder => _core.folder;
  @override
  Future<String> branch() => _local(() => _core.branch);
  @override
  Future<GitId?> head() => _local(() => _core.head?.let(gid));
  @override
  Future<GitId?> remoteHead() => _local(() => _core.remoteHead?.let(gid));
  @override
  Future<bool> isShallow() => _local(() => _git.isShallow);
  @override
  Future<bool> needsCloneCheckout() => _local(() => _core.head == null && _core.remoteHead != null);

  @override
  Future<void> setRemote(String url, {required String branch}) => _local(() {
        final writer = ConfigWriter(_git.gitDirectory);
        final file = File(p.join(_git.gitDirectory, 'config'));
        final config = file.existsSync() ? GitConfig.parse(file.readAsStringSync()) : GitConfig.empty;
        final specs = config.all('remote.origin.fetch');
        writer.set('remote.origin.url', url, ConfigScope.local);
        // One branch, like `git clone --single-branch`; a hand-made refspec is left alone.
        if (specs.isEmpty || specs.every(_singleBranch.hasMatch)) {
          writer.set('remote.origin.fetch', '+refs/heads/$branch:refs/remotes/origin/$branch', ConfigScope.local);
        }
        writer
          ..set('branch.$branch.remote', 'origin', ConfigScope.local)
          ..set('branch.$branch.merge', 'refs/heads/$branch', ConfigScope.local);
        _git.reloadConfig();
      });

  static final _singleBranch = RegExp(r'^\+?refs/heads/[^*]+:refs/remotes/origin/[^*]+$');

  @override
  Future<void> setFilter(GitFilter? filter) => _local(() {
        _core.rules
          ..filter = filter
          ..reload();
      });
  @override
  Future<String?> filterIdentity() => _local(() => _core.rules.filter?.identity);

  @override
  Future<void> acceptEncryptionRules() => _local(() => _core.rules
    ..kept.forget()
    ..reload());
  @override
  Future<void> restoreEncryptionRules() => _local(_core.rules.restoreEncryption);

  @override
  Future<List<GitChange>> status() => _local(() {
        final tracked = _core.headTree();
        return statusChanges(tracked, _core.tree.scan(tracked).tree);
      });

  @override
  Future<List<String>> leftOut() => _local(() {
        final head = _core.headTree();
        return [for (final key in _core.tree.leftOut()) ?head[key]?.path]..sort();
      });

  @override
  Future<List<String>> tooBig() async => _core.tree.tooBig;

  @override
  Future<void> leaveOutTooBig(String message, GitAuthor author, {required String backupName}) => _local(() {
        final head = _core.head, limit = _core.tree.largest();
        if (head == null || limit == null) return;
        final remote = _core.remoteHead;
        final theirs = {for (final e in flattenCommit(_git, remote).values) e.id};
        final scan = _core.tree.scan(_core.headTree(), store: true);
        final files = {
          for (final MapEntry(:key, :value) in scan.tree.entries)
            if (!value.isFile ||
                theirs.contains(value.id) ||
                (_git.objects.statObject(value.id)?.size ?? 0) <= limit)
              key: value,
        };
        _git.refs.write('refs/noteduo/$backupName', head, reflogMessage: 'backup');
        _core.moveBranch(_core.writeCommit(files, [?remote], message, author), 'without files too big', scan.stats);
      });

  @override
  Future<int> unpushedCount() => _local(() {
        final head = _core.head;
        if (head == null) return 0;
        final remote = _core.remoteHead;
        if (remote == null) {
          var count = 0;
          History(_git).walk([head], 1000, (_, _) {
            count++;
            return true;
          });
          return count;
        }
        return _git.countAheadBehind(head, remote)?.ahead ?? 0;
      });

  @override
  Future<List<GitChange>> notUploaded() => _local(() {
        final scan = _core.tree.scan(_core.headTree());
        return statusChanges(flattenCommit(_git, _core.remoteHead), scan.tree);
      });

  @override
  Future<({GitId id, List<GitChange> changes})?> commitWorkTree(String message, GitAuthor author) => _local(() {
        final head = _core.head;
        final tracked = _core.headTree();
        final scan = _core.tree.scan(tracked, store: true);
        final changes = statusChanges(tracked, scan.tree);
        if (changes.isEmpty) {
          // Vaults whose index was lost (or never written) get one on their next sync.
          if (_git.index == null) _core.tree.writeIndex(tracked, scan.stats);
          return null;
        }
        final id = _core.writeCommit(scan.tree, [?head], message, author);
        _core.moveBranch(id, 'commit', scan.stats);
        return (id: gid(id), changes: changes);
      });

  @override
  Future<GitId> commitWorkTreeAsNewRoot(String message, GitAuthor author, {required String backupName}) =>
      _local(() {
        final head = _core.head;
        final scan = _core.tree.scan(_core.headTree(), store: true);
        if (head != null) _git.refs.write('refs/noteduo/$backupName', head, reflogMessage: 'backup');
        // Submodule entries point at commits we don't have; a fresh history drops them.
        final files = {
          for (final e in scan.tree.entries)
            if (e.value.isFile || e.value.mode == FileMode.symlink) e.key: e.value,
        };
        final id = _core.writeCommit(files, const [], message, author);
        _core.moveBranch(id, 'new root', scan.stats);
        return gid(id);
      });

  Remote get _remote =>
      _git.remotes.named('origin') ?? (throw StateError('no remote: call setRemote first'));

  Credentials? _credentials(GitCredentials? c) =>
      c == null ? null : Credentials(username: c.username, password: c.token);

  @override
  Future<GitId?> fetch({GitCredentials? credentials, int? depth, GitProgressCallback? progress}) async {
    final remote = _remote;
    return guardNetwork(() async {
        progress?.call(const GitProgress(GitPhase.connecting));
        final result = await HttpExchange(client: _http, progress: progress)
            .run(() => gd.fetch(_git, remote, credentials: _credentials(credentials), depth: depth));
        final branch = _core.branch;
        final advertised = result.advertised['refs/heads/$branch'];
        if (advertised == null) {
          // Protocol v2 lists only the branches the refspec asks for: ask for all of them.
          final heads = result.advertised.keys.any((r) => r.startsWith('refs/heads/'))
              ? true
              : (await listRemote(remote.url, credentials: credentials, client: _http)).branches.isNotEmpty;
          if (heads) throw GitBranchNotFound(branch);
          return null;
        }
        if (!_git.objects.contains(advertised)) throw GitMissingObject(gid(advertised));
        if (_core.remoteHead != advertised) _git.refs.write(_core.trackingRef, advertised, reflogMessage: 'fetch');
        return gid(advertised);
      });
  }

  @override
  Future<void> push({GitCredentials? credentials, bool force = false, GitProgressCallback? progress}) =>
      guardNetwork(() async {
        final sent =
            await _uploader.upload(_remote.pushUrl, credentials: credentials, force: force, progress: progress);
        if (sent != null && _core.remoteHead != sent) _git.refs.write(_core.trackingRef, sent, reflogMessage: 'push');
      });

  @override
  Future<void> finishClone({GitProgressCallback? progress}) => _local(() {
        final remote = _core.remoteHead;
        if (_core.head != null || remote == null) return;
        _checkout.checkOutClone(remote, progress);
      });

  @override
  Future<PendingCheckout?> prepareMerge(GitId theirs,
          {required GitContentMerger merger,
          required ConflictCopyName copyName,
          required GitAuthor author,
          required String message}) =>
      _local(() => _checkout.prepareMerge(oid(theirs), merger, copyName, author, message));

  @override
  Future<List<MergeEvent>> completeCheckout(PendingCheckout pending,
          {Set<String> skip = const {}, required GitContentMerger merger, required ConflictCopyName copyName}) =>
      _local(() => _checkout.complete(pending, skip, merger, copyName));

  @override
  Future<bool> recoverInterruptedCheckout({required GitContentMerger merger, required ConflictCopyName copyName}) =>
      _local(() => _checkout.recover(merger, copyName));

  @override
  Future<void> hardReset(GitId target) => _local(() => _checkout.hardReset(oid(target)));

  @override
  Future<List<GitCheckoutChange>> changes(GitId? from, GitId to) =>
      _local(() => checkoutChanges(flattenCommit(_git, from == null ? null : oid(from)), flattenCommit(_git, oid(to))));

  @override
  Future<bool> isAncestor(GitId ancestor, GitId descendant) => _local(() {
        final a = oid(ancestor), d = oid(descendant);
        return _git.objects.contains(a) && _git.objects.contains(d) && (a == d || _git.isAncestorOf(a, d));
      });

  @override
  Future<void> saveBackupRef(String name, GitId id) =>
      _local(() => _git.refs.write('refs/noteduo/$name', oid(id), reflogMessage: 'backup'));

  @override
  Future<Uint8List> blob(GitId id) => _local(() => _core.rules.smudge(id.short, _core.stored(oid(id))));
  @override
  Future<Uint8List> storedBlob(GitId id) => _local(() => _core.stored(oid(id)));
  @override
  Future<CommitSummary> commitSummary(GitId id) => _local(() => History(_git).summary(oid(id)));
  @override
  Future<List<CommitSummary>> recentCommits({int limit = 30}) => _local(() => History(_git).recent(_core.head, limit));
  @override
  Future<List<FileVersion>> versions(String path, {int limit = 200}) =>
      _local(() => History(_git).versions(_core.head, path, limit));
  @override
  Future<List<DeletedFile>> deletedFiles() => _local(() => History(_git).deletedFiles(_core.head));

  @override
  Future<Uint8List?> committedContent(String path) => _local(() {
        final head = _core.head;
        if (head == null) return null;
        final entry = entryAt(_git, _git.objects.readTyped<Commit>(head).tree, path);
        if (entry == null || !entry.mode.isBlob) return null;
        return _core.rules.toWorkTree(path, _core.stored(entry.id));
      });

  @override
  Future<String?> committedAttributes() => _local(() {
        final commit = _core.remoteHead ?? _core.head;
        if (commit == null) return null;
        final entry = entryAt(_git, _git.objects.readTyped<Commit>(commit).tree, '.gitattributes');
        if (entry == null || !entry.mode.isBlob) return null;
        return utf8.decode(_core.stored(entry.id), allowMalformed: true);
      });

  @override
  Future<List<Uint8List>> storedSamples({int limit = 3}) => _local(() {
        final commit = _core.remoteHead ?? _core.head;
        final candidates = flattenCommit(_git, commit).values.where((e) {
          final name = p.posix.basename(e.path);
          return e.isFile && name != '.gitattributes' && name != '.gitignore';
        });
        // Encrypted ones first, looked for past the readable ones: a key is tried on them.
        final encrypted = <Uint8List>[], plain = <Uint8List>[];
        for (final (i, e) in candidates.indexed) {
          if (encrypted.length >= limit && i >= 200) break;
          final data = _core.stored(e.id);
          if (GitCrypt.isEncrypted(data)) {
            encrypted.add(data);
          } else if (i < 200) {
            plain.add(data);
          }
        }
        int bySize(Uint8List a, Uint8List b) => a.length.compareTo(b.length);
        return [...encrypted..sort(bySize), ...plain..sort(bySize)].take(limit).toList();
      });

  @override
  Future<void> close() => _local(_git.close);
}

extension<T extends Object> on T {
  R let<R>(R Function(T value) f) => f(this);
}
