// An upload that gets through: git_dart's own packs everything while a connection waits, holds
// it all in memory and starts over when anything goes wrong (internal 1365).
//
// - The pack is ready on disk before a connection is opened to send it.
// - A big upload goes in parts. Each is a commit on a ref of its own on the server
//   ([parkedRefs]; no branch, git clients and GitHub's pages don't show it) that names what has
//   arrived so far. A cut connection or a closed app costs one part: the next try sees the ref
//   and goes on. The last part moves the branch, all at once as ever, and the ref is deleted.
// - A part is about as much as the connection sends in [_aim]: less after a cut.
// - A server that takes no such ref gets everything in one go.
import 'dart:io';
import 'dart:math';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;
import 'package:vault/vault.dart' show whileSharedSync;

import '../git_errors.dart';
import '../git_types.dart';
import 'http_exchange.dart';
import 'outgoing.dart';
import 'pack_on_disk.dart';
import 'receive_pack.dart';
import 'remote_refs.dart';
import 'repo_core.dart';

/// Where what has arrived of an upload is kept on the server.
const parkedRefs = 'refs/noteduo/upload/';

final class Uploader {
  Uploader(this._core, this._client,
      {this.part = 16 << 20, this.smallestPart = 512 << 10});
  final RepoCore _core;
  final GitHttpClientFactory? _client;

  /// Bytes sent at once; what it learned about the connection stays for the next upload.
  int part;
  final int smallestPart;
  static const _largestPart = 64 << 20;
  static const _aim = Duration(seconds: 20);

  /// The server refused [parkedRefs].
  var _inOneGo = false;

  Repository get _git => _core.git;

  /// Sends the branch to [url]. Returns its commit, null when there is none.
  Future<ObjectId?> upload(String url,
      {GitCredentials? credentials, bool force = false, GitProgressCallback? progress}) async {
    final head = _core.head;
    if (head == null) return null;
    final branch = 'refs/heads/${_core.branch}';
    final exchange = HttpExchange(client: _client, progress: progress);
    final server = ReceivePack(RemoteAddress(url, credentials), exchange);

    var refs = await server.refs();
    var theirs = refs[branch];
    if (theirs != head) {
      _checkForward(theirs, head, force);
      final out = Outgoing.find(_git, head, refs.values);
      _checkSizes(out);
      final transfer = _Transfer(this, server, exchange, out, _parked(refs));
      final last = await transfer.park();
      if (transfer.parked > 0) {
        // That took a while: is the branch still where it was?
        refs = await transfer.guard(server.refs);
        theirs = refs[branch];
        if (theirs != head) _checkForward(theirs, head, force);
      }
      if (theirs != head) {
        final reason = (await transfer.send((ref: branch, from: theirs, to: head), last))[branch];
        if (reason != null) {
          final now = (await server.refs())[branch];
          if (now != head) throw now == theirs ? GitPushRejected(reason) : const GitPushRejectedStale();
        }
      }
      if (transfer.parkedAt case final own?) refs[own.ref] = own.tip;
    }
    await _clear(server, refs);
    return head;
  }

  /// The remote's branch must be part of what is sent: nobody's work is replaced.
  void _checkForward(ObjectId? theirs, ObjectId head, bool force) {
    if (force || theirs == null) return;
    if (!_git.objects.contains(theirs) || !_git.isAncestorOf(theirs, head)) throw const GitPushRejectedStale();
  }

  void _checkSizes(Outgoing out) {
    final limit = _core.tree.largest();
    if (limit == null) return;
    for (final o in out.content) {
      if (o.size > limit) throw GitFileTooBig(o.path, o.size, limit);
    }
  }

  /// An upload of this repository that didn't finish: only ours has commits we know.
  ({String ref, ObjectId tip})? _parked(Map<String, ObjectId> refs) => [
        for (final MapEntry(:key, :value) in refs.entries)
          if (key.startsWith(parkedRefs) && _git.objects.contains(value)) (ref: key, tip: value),
      ].firstOrNull;

  /// Deletes what was kept of this upload. If it fails, the next upload does it.
  Future<void> _clear(ReceivePack server, Map<String, ObjectId> refs) async {
    final own = [
      for (final MapEntry(:key, :value) in refs.entries)
        if (key.startsWith(parkedRefs) && _git.objects.contains(value)) (ref: key, from: value, to: null),
    ];
    if (own.isEmpty) return;
    try {
      await server.send(own);
    } on GitException {
      // The branch is there: that is what counts.
    }
  }

  /// [bytes] went in [took]: how much the next part is.
  void _went(int bytes, Duration took) {
    final fits = bytes * _aim.inMilliseconds / max(took.inMilliseconds, 1);
    part = fits.clamp(max(smallestPart, part ~/ 4), min(_largestPart, part * 4)).round();
  }

  void _failed() => part = max(smallestPart, part ~/ 4);
}

/// What one request sends: a pack, with that many bytes of files in it.
typedef _Part = ({PackOnDisk pack, int bytes});

/// One run of an upload.
final class _Transfer {
  _Transfer(this.uploader, this.server, this.exchange, this.out, this.parkedAt)
      : total = out.content.fold(0, (sum, o) => sum + o.size);
  final Uploader uploader;
  final ReceivePack server;
  final HttpExchange exchange;
  final Outgoing out;

  /// Bytes of files in all, and those that arrived and stay.
  final int total;
  int parked = 0;
  ({String ref, ObjectId tip})? parkedAt;
  var _next = 0;

  Repository get git => uploader._git;

  /// Sends all but the last part, and returns that one.
  Future<_Part> park() async {
    while (true) {
      final pack = PackOnDisk(git, File(p.join(git.gitDirectory, 'noteduo', 'upload.pack'))..createSync(recursive: true));
      final from = _next;
      var bytes = 0;
      while (_next < out.content.length) {
        if (!uploader._inOneGo && _next > from && pack.length >= uploader.part) break;
        final object = out.content[_next++];
        await pack.add(object, smaller: server.takesDifferences);
        bytes += object.size;
      }
      if (_next == out.content.length) {
        for (final commit in out.commits) {
          await pack.add(commit);
        }
        await pack.close();
        return (pack: pack, bytes: bytes);
      }
      final at = parkedAt, tip = await _note(out.content.sublist(from, _next), pack);
      await pack.close();
      final ref = at?.ref ?? '$parkedRefs${Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}';
      final watch = Stopwatch()..start();
      final refused = await send((ref: ref, from: at?.tip, to: tip), (pack: pack, bytes: bytes));
      if (refused.isNotEmpty) {
        uploader._inOneGo = true;
        _next = from;
        continue;
      }
      uploader._went(pack.length, watch.elapsed);
      parkedAt = (ref: ref, tip: tip);
      parked += bytes;
    }
  }

  /// A commit naming everything that has arrived once [now] has: by id, in one flat folder.
  /// It goes into [pack] too.
  Future<ObjectId> _note(List<OutgoingObject> now, PackOnDisk pack) async {
    final before = parkedAt?.tip;
    final entries = {
      if (before != null)
        for (final e in git.objects.readTyped<Tree>(git.objects.readTyped<Commit>(before).tree).entries) e.name: e,
      for (final o in now)
        o.id.hex: TreeEntry.named(
            mode: o.kind == ObjectKind.tree ? FileMode.directory : FileMode.regularFile, name: o.id.hex, id: o.id),
    };
    final tree = git.objects.write(Tree.build(entries.values));
    final commit = git.commitTree(
      tree: tree,
      message: 'Note Duo: an upload on its way (this ref goes when it is done)',
      author: git.objects.readTyped<Commit>(uploader._core.head!).author,
      parents: [?before],
      updateHead: false,
      sign: false,
    );
    await pack.add(OutgoingObject(tree, ObjectKind.tree, 0));
    await pack.add(OutgoingObject(commit, ObjectKind.commit, 0));
    return commit;
  }

  /// Sends [part] with [change]. Returns the refs refused, and why.
  Future<Map<String, String>> send(RefChange change, _Part part) => guard(() async {
        final file = part.pack.file, size = file.lengthSync();
        // In one go: what really goes over the line. In parts: of the files, as nobody knows yet
        // how small the rest gets.
        final whole = parked == 0 && change.ref.startsWith('refs/heads/');
        void sent(int count) {
          final done = min(1.0, count / size);
          exchange.report(
              () => GitProgress(GitPhase.uploading,
                  completed: whole ? (size * done).round() : parked + (part.bytes * done).round(),
                  total: whole ? size : total),
              matters: done == 0 || done == 1);
        }

        try {
          sent(0);
          return await server.send([change], pack: file, onSent: sent);
        } finally {
          try {
            whileSharedSync(file.deleteSync);
          } on FileSystemException {
            // Windows keeps a file still being read, when the connection was cut: that error is the
            // one to tell. The next upload writes over this file.
          }
        }
      });

  /// Runs [body]: a connection that goes says how much was kept.
  Future<T> guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on GitException catch (e) {
      final cut = switch (e) {
        GitNetworkError() || GitOffline() => true,
        // Too slow, too much at once, a proxy or the server itself in trouble.
        GitServerError(:final status) => status >= 500 || status == 408 || status == 413,
        _ => false,
      };
      if (!cut) rethrow;
      uploader._failed();
      throw GitUploadInterrupted(e, kept: parked);
    }
  }
}
