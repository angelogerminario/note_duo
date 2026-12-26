// Walking commits for the history views: recent commits, a file's versions, deleted files. Newest
// first by committer date; a shallow clone's boundary and missing parents end the walk quietly.
import 'package:git_dart/git_dart.dart';

import '../git_types.dart';
import 'flat_tree.dart';

final class History {
  History(this.git) : _shallow = git.shallowCommits;
  final Repository git;
  final Set<ObjectId> _shallow;

  Commit? commit(ObjectId id) => git.objects.contains(id) ? git.objects.readTyped<Commit>(id) : null;

  /// Parents we have (none past the shallow boundary).
  List<ObjectId> parents(ObjectId id) {
    if (_shallow.contains(id)) return const [];
    final c = commit(id);
    return c == null ? const [] : [for (final p in c.parents) if (git.objects.contains(p)) p];
  }

  /// Visits commits newest first; [visit] returns false to stop.
  void walk(List<ObjectId> heads, int limit, bool Function(ObjectId id, Commit commit) visit) {
    final queue = <(ObjectId, Commit)>[
      for (final h in heads)
        if (commit(h) case final c?) (h, c),
    ];
    final seen = {...heads};
    var count = 0;
    while (queue.isNotEmpty && count < limit) {
      // Small queues: a linear max keeps this simple.
      var newest = 0;
      for (var i = 1; i < queue.length; i++) {
        if (queue[i].$2.committer.seconds > queue[newest].$2.committer.seconds) newest = i;
      }
      final (id, c) = queue.removeAt(newest);
      count++;
      if (!visit(id, c)) return;
      if (_shallow.contains(id)) continue;
      for (final parent in c.parents) {
        if (!seen.add(parent)) continue;
        if (commit(parent) case final pc?) queue.add((parent, pc));
      }
    }
  }

  CommitSummary summary(ObjectId id, [Commit? known]) {
    final c = known ?? git.objects.readTyped<Commit>(id);
    final message = c.message;
    return CommitSummary(
      id: gid(id),
      summary: c.summary,
      message: message,
      date: c.committer.utc,
      authorName: c.author.name,
      device: trailer(message, 'Device'),
      parentCount: c.parents.length,
    );
  }

  List<CommitSummary> recent(ObjectId? head, int limit) {
    if (head == null) return const [];
    final out = <CommitSummary>[];
    walk([head], limit, (id, c) {
      out.add(summary(id, c));
      return true;
    });
    return out;
  }

  /// Versions of [path], newest first: commits that changed its content, following renames
  /// (a rename alone isn't a version: the commit that made the content stands for it).
  List<FileVersion> versions(ObjectId? head, String path, int limit) {
    if (head == null) return const [];
    final stored = storedPath(git.objects.readTyped<Commit>(head).tree, path) ?? path;
    final out = <FileVersion>[];
    for (final entry in fileHistory(git, stored, start: head)) {
      final blob = entry.blob;
      if (blob == null) continue;
      final version = FileVersion(summary(entry.commit.id, entry.commit), gid(blob), entry.path);
      if (out.isNotEmpty && out.last.blob == version.blob) {
        out.last = version;
      } else if (out.length == limit) {
        break;
      } else {
        out.add(version);
      }
    }
    return out;
  }

  /// [path] as spelled in [tree] (names compared NFC), or null when it isn't there.
  String? storedPath(ObjectId tree, String path) {
    final names = <String>[];
    var current = tree;
    final parts = path.split('/');
    for (var i = 0; i < parts.length; i++) {
      final key = pathKey(parts[i]);
      final entry = git.objects.readTyped<Tree>(current).entries.where((e) => pathKey(e.name) == key).firstOrNull;
      if (entry == null) return null;
      names.add(entry.name);
      if (i < parts.length - 1) {
        if (!entry.mode.isTree) return null;
        current = entry.id;
      }
    }
    return names.join('/');
  }

  /// Files deleted in recent history that don't exist at [head], newest deletion first.
  /// Files moved (same content under a new name in the same commit) aren't listed.
  List<DeletedFile> deletedFiles(ObjectId? head, {int scanLimit = 500}) {
    if (head == null) return const [];
    final current = flattenCommit(git, head);
    final out = <String, DeletedFile>{};
    walk([head], scanLimit, (id, c) {
      final parent = parents(id).firstOrNull;
      if (parent == null || c.parents.length != 1) return true;
      final parentTree = git.objects.readTyped<Commit>(parent).tree;
      final changes = changedPaths(git, parentTree, c.tree);
      // Content added under another name in the same commit was moved, not deleted.
      final added = {for (final ch in changes) if (ch.before == null && ch.after != null) ch.after!.id};
      for (final change in changes) {
        final old = change.before;
        if (old == null || change.after != null || !old.mode.isBlob || added.contains(old.id)) continue;
        final key = pathKey(change.path);
        if (current.containsKey(key) || out.containsKey(key)) continue;
        out[key] = DeletedFile(change.path, summary(id, c), gid(old.id));
      }
      return true;
    });
    return out.values.toList()..sort((a, b) => b.deletedIn.date.compareTo(a.deletedIn.date));
  }
}

/// The value of the last `Key: value` line of [message].
String? trailer(String message, String key) {
  for (final line in message.split('\n').reversed) {
    if (line.startsWith('$key: ')) return line.substring(key.length + 2).trim();
  }
  return null;
}
