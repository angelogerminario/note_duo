// Merging the remote branch and updating the folder.
// Two steps so the app can merge open notes in memory in between:
// 1. prepare computes the result, writes the merge commit object and a journal;
// 2. complete updates the files (protecting edits made since the last commit) and moves the
//    branch. A journal left by a crash is finished on the next launch.
import 'dart:convert';
import 'dart:io';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;
import 'package:vault/vault.dart' show whileSharedSync;

import '../../merge/text_merge.dart' show MergeSide;
import '../git_types.dart';
import 'flat_tree.dart';
import 'repo_core.dart';
import 'tree_merge.dart';
import 'work_tree.dart';

final class Checkout {
  Checkout(this.core);
  final RepoCore core;

  Repository get git => core.git;
  File get _journal => File(p.join(git.gitDirectory, 'noteduo', 'checkout.json'));

  PendingCheckout? prepareMerge(
    ObjectId theirs,
    GitContentMerger merger,
    ConflictCopyName copyName,
    GitAuthor author,
    String message,
  ) {
    final head = core.head;
    final oldTree = core.headTree();
    var kind = CheckoutKind.fastForward;
    var target = theirs;
    var events = <MergeEvent>[];
    if (head != null) {
      if (head == theirs || git.isAncestorOf(theirs, head)) return null;
      if (!git.isAncestorOf(head, theirs)) {
        final bases = mergeBases(git, head, theirs);
        core.rules.reload();
        final merged = TreeMerger(
          git,
          core.rules,
          merger,
          copyName,
        ).merge(flattenCommit(git, bases.firstOrNull), oldTree, flattenCommit(git, theirs));
        events = merged.events;
        target = core.writeCommit(merged.tree, [head, theirs], message, author);
        kind = CheckoutKind.merge;
      }
    }
    final newTree = flattenCommit(git, target);
    core.rules.ensureFilters(git, newTree);
    _journal
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'target': target.hex, 'from': ?head?.hex}));
    return PendingCheckout(
      kind,
      gid(target),
      head == null ? null : gid(head),
      checkoutChanges(oldTree, newTree),
      events,
    );
  }

  List<MergeEvent> complete(
    PendingCheckout pending,
    Set<String> skip,
    GitContentMerger merger,
    ConflictCopyName copyName,
  ) {
    final events = <MergeEvent>[];
    final target = oid(pending.target);
    final newTree = flattenCommit(git, target);
    final known = core.tree.indexStats(newTree);
    final tree = core.tree;
    final absent = tree.absentIn(newTree), wasAbsent = tree.absentIn(core.headTree());
    core.rules.reload();
    // .gitattributes first, so the other files are compared and written with the right filters.
    // Where `note.md` and `Note.md` are one file, deletions next: a renamed capital would else be
    // written and then deleted by its old name.
    int turn(GitCheckoutChange c) =>
        c.path.endsWith('.gitattributes') ? 0 : (tree.ignoresCase && c.after == null ? 1 : 2);
    final changes = [...pending.changes]
      ..sort((a, b) {
        final order = turn(a) - turn(b);
        return order != 0 ? order : a.path.compareTo(b.path);
      });
    for (final change in changes) {
      final key = pathKey(change.path);
      if (skip.contains(key)) {
        known.remove(key);
        continue;
      }
      // A file this disk can't hold stays out of the folder (WorkTree): never read or written as
      // the one it would be mistaken for.
      if (absent.contains(key) || (change.after == null && wasAbsent.contains(key))) {
        known.remove(key);
        continue;
      }
      final current = isGitkeep(change.path) ? null : tree.currentId(change.path);
      final before = change.before, after = change.after;
      if (after != null) {
        if (!after.mode.isFile) continue;
        if (current?.hex == after.id.hex) {
          known.remove(key); // same content, unknown stat: re-hashed once
          continue;
        }
        final data = core.rules.toWorkTree(after.path, core.stored(oid(after.id)));
        if (current == null || current.hex == before?.id.hex) {
          final stat = tree.write(after.path, data);
          if (stat != null) known[key] = stat;
          continue;
        }
        // Edited here after the commit: merge, keep both on overlap.
        known.remove(key);
        final local = tree.read(change.path);
        final base = before == null ? null : core.rules.toWorkTree(change.path, core.stored(oid(before.id)));
        if (base != null && bytesEqual(base, local)) {
          tree.write(after.path, data); // same content, only stored differently
          continue;
        }
        switch (merger.merge(change.path, base, local, data)) {
          case ContentMerged(data: final merged):
            tree.write(after.path, merged);
          case ContentConflict(:final merged):
            tree.write(after.path, merged);
            final copy = copyName(after.path);
            tree.write(copy, data);
            events.add(MergeConflict(after.path, copy));
        }
      } else if (before != null) {
        // Missing here too: still prune the folder (a deleted `.gitkeep` = a deleted empty folder).
        if (current == null || current.hex == before.id.hex) {
          tree.remove(before.path);
        } else {
          events.add(KeptEditedFile(before.path, MergeSide.theirs));
        }
      }
    }
    _restoreLeftOut({...wasAbsent, ...tree.leftOut()}.difference(absent), newTree, known);
    core.moveBranch(target, pending.kind == CheckoutKind.merge ? 'merge' : 'fast-forward', known);
    _clearJournal();
    return events;
  }

  /// Finishes a checkout a crash interrupted. Returns whether there was one.
  bool recover(GitContentMerger merger, ConflictCopyName copyName) {
    final Map<String, Object?> journal;
    try {
      journal = (jsonDecode(_journal.readAsStringSync()) as Map).cast<String, Object?>();
    } on Object {
      return false;
    }
    final target = journal['target'], from = journal['from'];
    if (target is! String ||
        !git.objects.contains(ObjectId.fromHex(target)) ||
        core.head?.hex != (from is String ? from : null)) {
      _clearJournal();
      return false;
    }
    final targetId = ObjectId.fromHex(target);
    final pending = PendingCheckout(
      CheckoutKind.merge,
      gid(targetId),
      from is String ? GitId(from) : null,
      checkoutChanges(core.headTree(), flattenCommit(git, targetId)),
      const [],
    );
    complete(pending, const {}, merger, copyName);
    return true;
  }

  /// Makes the folder and branch exactly [target]; local changes are discarded. Ignored
  /// files are left alone.
  void hardReset(ObjectId target) {
    final wanted = flattenCommit(git, target);
    core.rules.reload();
    core.rules.ensureFilters(git, wanted);
    final scan = core.tree.scan(core.headTree());
    final known = <String, FileStatKey>{};
    final absent = core.tree.absentIn(wanted);
    // The old spelling of a name whose capitals changed goes before the new one is written:
    // where they are one file, it would take the new one along.
    final spelled = {
      if (core.tree.ignoresCase)
        for (final key in wanted.keys) key.toLowerCase(),
    };
    void removeStale({required bool respelled}) => scan.tree.forEach((key, entry) {
      if (wanted.containsKey(key) || !entry.isFile) return;
      if (spelled.contains(key.toLowerCase()) == respelled) core.tree.remove(entry.path);
    });
    removeStale(respelled: true);
    for (final entry in _attributesFirst(wanted.values)) {
      final key = pathKey(entry.path);
      if (absent.contains(key)) continue;
      final here = scan.tree[key];
      if (here != null && here.id == entry.id) {
        if (scan.stats[key] case final stat?) known[key] = stat;
        continue;
      }
      final stat = core.tree.write(entry.path, core.rules.toWorkTree(entry.path, core.stored(entry.id)));
      if (stat != null) known[key] = stat;
    }
    removeStale(respelled: false);
    core.moveBranch(target, 'reset', known);
    _clearJournal();
  }

  /// Writes the files of a downloaded clone.
  void checkOutClone(ObjectId commit, GitProgressCallback? progress) {
    final files = flattenCommit(git, commit);
    core.rules.reload();
    core.rules.ensureFilters(git, files);
    final ordered = _attributesFirst(files.values);
    final known = <String, FileStatKey>{};
    var done = 0;
    final absent = core.tree.absentIn(files);
    for (final entry in ordered) {
      final stat = absent.contains(pathKey(entry.path))
          ? null
          : core.tree.write(entry.path, core.rules.toWorkTree(entry.path, core.stored(entry.id)));
      if (stat != null) known[pathKey(entry.path)] = stat;
      done++;
      if (done % 50 == 0 || done == ordered.length) {
        progress?.call(GitProgress(GitPhase.writingFiles, completed: done, total: ordered.length));
      }
    }
    core.moveBranch(commit, 'clone', known);
  }

  /// Writes the files of [keys] left out until now that this disk can hold in [tree] (the other
  /// spelling of `Todo.md` went), unless a file of that name is here already: their own change,
  /// if any, was skipped as a left-out file's.
  void _restoreLeftOut(Set<String> keys, FlatTree tree, Map<String, FileStatKey> known) {
    for (final key in keys) {
      final entry = tree[key];
      if (entry == null || !entry.isFile || isGitkeep(entry.path) || core.tree.currentId(entry.path) != null) {
        continue;
      }
      final stat = core.tree.write(entry.path, core.rules.toWorkTree(entry.path, core.stored(entry.id)));
      if (stat != null) known[key] = stat;
    }
  }

  /// Files only, `.gitattributes` first (the others are written through its filters).
  static List<FlatEntry> _attributesFirst(Iterable<FlatEntry> entries) =>
      entries.where((e) => e.isFile).toList()..sort((a, b) {
        final x = a.path.endsWith('.gitattributes'), y = b.path.endsWith('.gitattributes');
        return x != y ? (x ? -1 : 1) : a.path.compareTo(b.path);
      });

  void _clearJournal() {
    if (_journal.existsSync()) whileSharedSync(_journal.deleteSync);
  }
}
