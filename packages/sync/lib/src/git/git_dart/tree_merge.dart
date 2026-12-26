// Three-way merge of whole trees with Note Duo's rules. git_dart's own merge() can't be
// used: it merges stored blobs (ciphertext under git-crypt), refuses unrelated histories and
// writes conflict markers.
// - nothing is lost: an edit beats a delete; overlapping edits keep ours in place and theirs
//   as a conflict copy next to it;
// - renames are followed (exact content, then ≥ 50% shared lines), so an edit made to the
//   old name lands in the new one;
// - contents are merged on file content (decrypted) by the app's [GitContentMerger].
import 'dart:convert';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;

import '../../merge/text_merge.dart' show MergeSide;
import '../git_types.dart';
import 'flat_tree.dart';
import 'git_rules.dart';

final class TreeMerger {
  TreeMerger(this.git, this.rules, this.content, this.copyName);
  final Repository git;
  final GitRules rules;
  final GitContentMerger content;
  final ConflictCopyName copyName;

  ({FlatTree tree, List<MergeEvent> events}) merge(FlatTree base, FlatTree ours, FlatTree theirs) {
    final events = <MergeEvent>[];
    final oursRenames = detectRenames(base, ours);
    final theirsRenames = detectRenames(base, theirs);
    final result = <String, FlatEntry>{};
    final handled = <String>{}; // side keys consumed by the base pass

    for (final MapEntry(:key, value: b) in base.entries) {
      final oursKey = ours.containsKey(key) ? key : oursRenames[key];
      final theirsKey = theirs.containsKey(key) ? key : theirsRenames[key];
      final o = oursKey == null ? null : ours[oursKey];
      final t = theirsKey == null ? null : theirs[theirsKey];
      if (oursKey != null) handled.add('o:$oursKey');
      if (theirsKey != null) handled.add('t:$theirsKey');

      // Where the file ends up: a rename on either side wins (ours first).
      var targetKey = key;
      if (oursRenames[key] case final r? when !ours.containsKey(key)) {
        targetKey = r;
        events.add(Renamed(b.path, ours[r]!.path, MergeSide.ours));
      } else if (theirsRenames[key] case final r? when !theirs.containsKey(key)) {
        targetKey = r;
        events.add(Renamed(b.path, theirs[r]!.path, MergeSide.theirs));
      }
      final targetPath =
          (oursKey == targetKey ? o?.path : null) ?? (theirsKey == targetKey ? t?.path : null) ?? b.path;

      switch ((o, t)) {
        case (null, null):
          continue; // deleted on both sides
        case (final o?, null):
          if (o.id == b.id && o.mode == b.mode && oursKey == key) continue; // theirs deleted, ours untouched
          events.add(KeptEditedFile(o.path, MergeSide.theirs));
          result[targetKey] = FlatEntry(targetPath, o.mode, o.id);
        case (null, final t?):
          if (t.id == b.id && t.mode == b.mode && theirsKey == key) continue;
          events.add(KeptEditedFile(t.path, MergeSide.ours));
          result[targetKey] = FlatEntry(targetPath, t.mode, t.id);
        case (final o?, final t?):
          final mode = o.mode != b.mode ? o.mode : t.mode;
          result[targetKey] = FlatEntry(targetPath, mode, _mergeContent(targetPath, b.id, o.id, t.id, mode, result, events));
      }
    }

    // Files new on one side or both.
    for (final MapEntry(:key, value: o) in ours.entries) {
      if (handled.contains('o:$key') || base.containsKey(key)) continue;
      final t = theirs[key];
      final existing = result[key];
      if (t != null && !handled.contains('t:$key')) {
        handled.add('t:$key');
        result[key] = FlatEntry(o.path, o.mode, _mergeContent(o.path, null, o.id, t.id, o.mode, result, events));
      } else if (existing != null && existing.id != o.id) {
        // A rename on their side landed on a name we created: merge as two adds.
        result[key] = FlatEntry(o.path, o.mode, _mergeContent(o.path, null, o.id, existing.id, o.mode, result, events));
      } else {
        result[key] = o;
      }
    }
    for (final MapEntry(:key, value: t) in theirs.entries) {
      if (handled.contains('t:$key') || base.containsKey(key)) continue;
      final existing = result[key];
      if (existing != null && existing.id != t.id) {
        result[key] = FlatEntry(existing.path, existing.mode,
            _mergeContent(existing.path, null, existing.id, t.id, existing.mode, result, events));
      } else {
        result[key] ??= t;
      }
    }
    return (tree: result, events: events);
  }

  Uint8List _read(ObjectId id, String path) => rules.toWorkTree(path, git.objects.readTyped<Blob>(id).content);

  ObjectId _write(Uint8List data, String path) => git.objects.write(Blob(rules.toGit(path, data, keep: true)));

  /// Merges one file's contents; on overlap also adds theirs as a conflict copy.
  ObjectId _mergeContent(String path, ObjectId? base, ObjectId ours, ObjectId theirs, FileMode mode,
      Map<String, FlatEntry> result, List<MergeEvent> events) {
    if (ours == theirs || base == theirs) return ours;
    if (base == ours) return theirs;
    if (!mode.isBlob) return ours; // symlinks, submodules: keep ours
    final o = _read(ours, path), t = _read(theirs, path);
    final b = base == null ? null : _read(base, path);
    if (bytesEqual(o, t)) return ours;
    switch (content.merge(path, b, o, t)) {
      case ContentMerged(:final data):
        return _write(data, path);
      case ContentConflict(:final merged):
        final copy = _uniqueCopyPath(copyName(path), result);
        result[pathKey(copy)] = FlatEntry(copy, mode, _write(t, copy));
        events.add(MergeConflict(path, copy));
        return _write(merged, path);
    }
  }

  String _uniqueCopyPath(String path, FlatTree tree) {
    if (!tree.containsKey(pathKey(path))) return path;
    final ext = p.posix.extension(path);
    final stem = path.substring(0, path.length - ext.length);
    for (var n = 2;; n++) {
      final candidate = '$stem $n$ext';
      if (!tree.containsKey(pathKey(candidate))) return candidate;
    }
  }

  /// Base key → side key for files that moved. Exact content first, then similar text.
  Map<String, String> detectRenames(FlatTree base, FlatTree side) {
    final deleted = {
      for (final e in base.entries)
        if (!side.containsKey(e.key) && e.value.isFile) e.key: e.value,
    };
    final added = {
      for (final e in side.entries)
        if (!base.containsKey(e.key) && e.value.isFile) e.key: e.value,
    };
    if (deleted.isEmpty || added.isEmpty) return {};
    final renames = <String, String>{};
    final addedById = <ObjectId, List<String>>{};
    for (final e in added.entries) {
      addedById.putIfAbsent(e.value.id, () => []).add(e.key);
    }
    final remaining = <String, FlatEntry>{};
    for (final key in deleted.keys.toList()..sort()) {
      final candidates = addedById[deleted[key]!.id];
      if (candidates != null && candidates.isNotEmpty) {
        // Prefer a candidate with the same file name (moved to another folder).
        final name = p.posix.basename(key);
        final i = candidates.indexWhere((c) => p.posix.basename(c) == name);
        final target = candidates.removeAt(i < 0 ? 0 : i);
        renames[key] = target;
        added.remove(target);
      } else {
        remaining[key] = deleted[key]!;
      }
    }
    // Similar text (edited and renamed in one go): line overlap ≥ 50%.
    if (remaining.isEmpty || added.isEmpty || remaining.length * added.length > 2500) return renames;
    Set<String>? lines(FlatEntry e) {
      final Uint8List data;
      try {
        data = _read(e.id, e.path);
      } on Exception {
        return null;
      }
      if (data.length >= 512 << 10 || data.contains(0)) return null;
      return utf8.decode(data, allowMalformed: true).split('\n').where((l) => l.isNotEmpty).toSet();
    }

    final addedLines = {for (final e in added.entries) e.key: lines(e.value)};
    for (final key in remaining.keys.toList()..sort()) {
      final a = lines(remaining[key]!);
      if (a == null || a.isEmpty) continue;
      String? best;
      var bestScore = 0.0;
      addedLines.forEach((candidate, b) {
        if (b == null) return;
        final union = a.union(b).length;
        final score = a.intersection(b).length / (union < 1 ? 1 : union);
        if (score >= 0.5 && score > bestScore) (best, bestScore) = (candidate, score);
      });
      if (best case final target?) {
        renames[key] = target;
        addedLines.remove(target);
      }
    }
    return renames;
  }
}

bool bytesEqual(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
