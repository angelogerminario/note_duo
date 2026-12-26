// What an upload has to send: the objects of the commits the remote doesn't have. Only commits
// and folders are read for it, never a file (a file's size comes from its header).
import 'package:git_dart/git_dart.dart';

final class OutgoingObject {
  const OutgoingObject(this.id, this.kind, this.size, {this.path = '', this.before});
  final ObjectId id;
  final ObjectKind kind;

  /// Bytes, before compression.
  final int size;
  final String path;

  /// What stood at [path] before: the remote has it, or it comes earlier in the same list. The
  /// object can be sent as its difference from this.
  final ObjectId? before;
}

final class Outgoing {
  Outgoing._(this.content, this.commits);

  /// Files and folders, each after everything it needs.
  final List<OutgoingObject> content;

  /// Oldest first; they need all of [content].
  final List<OutgoingObject> commits;

  /// Everything [head] holds that is reachable from none of [have] (what the remote's refs
  /// point at; those we don't know are passed over). Now and then an old version the remote
  /// still has in its history is sent again: harmless, and finding out would mean reading it all.
  factory Outgoing.find(Repository git, ObjectId head, Iterable<ObjectId> have) {
    final store = git.objects;
    final theirs = [
      for (final id in have.toSet())
        if (store.contains(id) && store.statObject(id)?.kind == ObjectKind.commit) id,
    ];
    final shallow = git.shallowCommits;
    List<ObjectId> parents(ObjectId id, Commit commit) => [
          if (!shallow.contains(id))
            for (final parent in commit.parents)
              if (store.contains(parent)) parent,
        ];

    final fresh = _newCommits(store, head, theirs, parents);
    final isFresh = {for (final (id, _) in fresh) id};

    // Every file and folder the remote has, from the newest commits it has.
    final known = <ObjectId>{};
    void had(ObjectId tree) {
      if (!known.add(tree) || !store.contains(tree)) return;
      for (final entry in store.readTyped<Tree>(tree).entries) {
        if (entry.mode.isTree) {
          had(entry.id);
        } else {
          known.add(entry.id);
        }
      }
    }

    for (final id in theirs) {
      had(store.readTyped<Commit>(id).tree);
    }
    for (final (id, commit) in fresh) {
      for (final parent in parents(id, commit)) {
        if (!isFresh.contains(parent)) had(store.readTyped<Commit>(parent).tree);
      }
    }

    final content = <OutgoingObject>[];
    void add(ObjectId id, ObjectKind kind, String path, ObjectId? before) {
      final stat = store.statObject(id) ?? (throw MissingObjectException(id));
      content.add(OutgoingObject(id, kind, stat.size, path: path, before: before));
    }

    void walk(ObjectId id, String path, List<ObjectId> before) {
      if (known.contains(id)) return;
      final older = [
        for (final tree in before) {for (final e in store.readTyped<Tree>(tree).entries) e.name: e},
      ];
      for (final entry in store.readTyped<Tree>(id).entries) {
        if (entry.mode.isSubmodule || known.contains(entry.id)) continue;
        final at = path.isEmpty ? entry.name : '$path/${entry.name}';
        final was = [
          for (final tree in older)
            if (tree[entry.name] case final e? when e.mode.isTree == entry.mode.isTree && !e.mode.isSubmodule) e.id,
        ];
        if (entry.mode.isTree) {
          walk(entry.id, at, was);
        } else {
          add(entry.id, ObjectKind.blob, at, was.where(known.contains).firstOrNull);
          known.add(entry.id);
        }
      }
      add(id, ObjectKind.tree, path, before.where(known.contains).firstOrNull);
      known.add(id);
    }

    final commits = <OutgoingObject>[];
    for (final (id, commit) in fresh) {
      walk(commit.tree, '', [for (final p in parents(id, commit)) store.readTyped<Commit>(p).tree]);
      commits.add(OutgoingObject(id, ObjectKind.commit, store.statObject(id)!.size));
    }
    return Outgoing._(content, commits);
  }

  /// The commits [head] has and [theirs] don't, oldest first. Newest first by date from both
  /// sides, until only commits of theirs are left (a clock set wrong only makes it look further).
  static List<(ObjectId, Commit)> _newCommits(ObjectStore store, ObjectId head, List<ObjectId> theirs,
      List<ObjectId> Function(ObjectId, Commit) parents) {
    final had = {...theirs};
    final queue = {for (final id in {head, ...theirs}) id: store.readTyped<Commit>(id)};
    final ours = <ObjectId, Commit>{};
    while (queue.keys.any((id) => !had.contains(id))) {
      final MapEntry(key: id, value: commit) =
          queue.entries.reduce((a, b) => b.value.committer.seconds > a.value.committer.seconds ? b : a);
      queue.remove(id);
      final isTheirs = had.contains(id);
      if (!isTheirs) ours[id] = commit;
      for (final parent in parents(id, commit)) {
        // Newly found to be theirs: looked at again, for its parents are theirs too.
        final look = isTheirs ? had.add(parent) : !ours.containsKey(parent) && !had.contains(parent);
        if (look) queue[parent] ??= store.readTyped<Commit>(parent);
      }
    }
    return [
      for (final MapEntry(key: id, value: commit) in ours.entries.toList().reversed)
        if (!had.contains(id)) (id, commit),
    ];
  }
}
