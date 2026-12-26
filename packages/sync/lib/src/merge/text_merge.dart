import 'package:obsidian_md/obsidian_md.dart' show SourceRange, TextEdit;

import 'token_diff.dart';

// Three-way text merge (diff3) at word granularity, used by git sync.
//
// Two devices editing one note at the same time merge cleanly unless they changed the same
// words. Real overlaps are resolved in favour of one side (the device you're holding) and
// reported, so the caller can keep the other version as a conflict copy: nothing is lost and no
// conflict markers ever end up in a note (Obsidian would show them as text).

enum MergeSide { ours, theirs }

/// A place where both sides changed the same words differently.
final class TextConflict {
  const TextConflict(this.range, {required this.base, required this.ours, required this.theirs});

  /// Where the chosen side's text sits in the merged result (UTF-16).
  final SourceRange range;
  final String base, ours, theirs;

  @override
  bool operator ==(Object other) =>
      other is TextConflict &&
      other.range == range &&
      other.base == base &&
      other.ours == ours &&
      other.theirs == theirs;

  @override
  int get hashCode => Object.hash(range, base, ours, theirs);

  @override
  String toString() => 'TextConflict($range, base: "$base", ours: "$ours", theirs: "$theirs")';
}

final class TextMergeResult {
  const TextMergeResult(this.text, [this.conflicts = const []]);

  final String text;
  final List<TextConflict> conflicts;

  bool get isClean => conflicts.isEmpty;

  @override
  String toString() => 'TextMergeResult("$text", $conflicts)';
}

/// A two-way comparison in line blocks, for showing a conflict side by side.
sealed class DiffBlock {
  const DiffBlock();
}

/// Lines both versions have.
final class SameBlock extends DiffBlock {
  const SameBlock(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is SameBlock && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'SameBlock("$text")';
}

/// Lines that differ: [mine] in one version, [theirs] in the other (either may be empty).
final class DifferentBlock extends DiffBlock {
  const DifferentBlock({required this.mine, required this.theirs});

  final String mine, theirs;

  @override
  bool operator ==(Object other) => other is DifferentBlock && other.mine == mine && other.theirs == theirs;

  @override
  int get hashCode => Object.hash(mine, theirs);

  @override
  String toString() => 'DifferentBlock(mine: "$mine", theirs: "$theirs")';
}

abstract final class TextMerge {
  /// Merges [ours] and [theirs], both edited from [base]. Overlapping changes keep [prefer]'s
  /// text and are listed in `conflicts`.
  static TextMergeResult merge(
      {required String base, required String ours, required String theirs, MergeSide prefer = MergeSide.ours}) {
    if (ours == theirs || base == theirs) return TextMergeResult(ours);
    if (base == ours) return TextMergeResult(theirs);
    for (final granularity in DiffGranularity.values) {
      final result = _merge(base, ours, theirs, prefer, granularity);
      if (result != null) return result;
    }
    // Too different to align: one conflict covering everything.
    final chosen = prefer == MergeSide.ours ? ours : theirs;
    return TextMergeResult(
        chosen, [TextConflict(SourceRange(0, chosen.length), base: base, ours: ours, theirs: theirs)]);
  }

  static TextMergeResult? _merge(
      String base, String ours, String theirs, MergeSide prefer, DiffGranularity granularity) {
    final b = TokenDiff.tokenize(base, granularity);
    final o = TokenDiff.tokenize(ours, granularity);
    final t = TokenDiff.tokenize(theirs, granularity);
    final [bi, oi, ti] = internTokens([b, o, t]);
    final ho = diffTokenIds(bi, oi);
    if (ho == null) return null;
    final ht = diffTokenIds(bi, ti);
    if (ht == null) return null;

    final changes = [
      for (final h in ho) _Change(MergeSide.ours, h),
      for (final h in ht) _Change(MergeSide.theirs, h),
    ]..sort((x, y) => x.start != y.start ? x.start - y.start : x.end - y.end);

    // Connected components of conflicting changes (union-find; hunk counts are small).
    final parent = List.generate(changes.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    for (var i = 0; i < changes.length; i++) {
      for (var j = i + 1; j < changes.length; j++) {
        // Sorted by start: once a change starts past i's end, nothing later overlaps i.
        if (changes[j].start > changes[i].end) break;
        if (changes[i].conflictsWith(changes[j])) parent[find(j)] = find(i);
      }
    }
    final groups = <int, List<_Change>>{};
    for (var i = 0; i < changes.length; i++) {
      (groups[find(i)] ??= []).add(changes[i]);
    }
    final ordered = [for (final g in groups.values) _Group(g)]
      ..sort((x, y) => x.start != y.start ? x.start - y.start : x.end - y.end);

    final out = StringBuffer();
    var outLength = 0;
    final conflicts = <TextConflict>[];
    var cursor = 0;
    void append(String text) {
      out.write(text);
      outLength += text.length;
    }

    for (final group in ordered) {
      append(b.sublist(cursor, group.start).join());
      cursor = group.end;
      final oursChanges = group.changes.where((c) => c.side == MergeSide.ours).toList();
      final theirsChanges = group.changes.where((c) => c.side == MergeSide.theirs).toList();
      final oursText = _apply(oursChanges, b, group, o);
      final theirsText = _apply(theirsChanges, b, group, t);
      if (theirsChanges.isEmpty || oursText == theirsText) {
        append(oursText);
      } else if (oursChanges.isEmpty) {
        append(theirsText);
      } else {
        final start = outLength;
        append(prefer == MergeSide.ours ? oursText : theirsText);
        conflicts.add(TextConflict(SourceRange(start, outLength),
            base: b.sublist(group.start, group.end).join(), ours: oursText, theirs: theirsText));
      }
    }
    append(b.sublist(cursor).join());
    return TextMergeResult(out.toString(), conflicts);
  }

  /// One side's text for the group's base range, with that side's changes applied.
  static String _apply(List<_Change> changes, List<String> base, _Group group, List<String> side) {
    final out = StringBuffer();
    var cursor = group.start;
    for (final change in changes..sort((x, y) => x.start - y.start)) {
      out
        ..writeAll(base.sublist(cursor, change.start))
        ..writeAll(side.sublist(change.hunk.newStart, change.hunk.newEnd));
      cursor = change.end;
    }
    out.writeAll(base.sublist(cursor, group.end));
    return out.toString();
  }

  // MARK: Two-way

  /// Both versions of a file that was created on two devices independently (no common base):
  /// lines both have are kept once, lines only one has are all kept (ours first). Two daily
  /// notes made from the same template merge into one with both days' writing.
  static String union(String ours, String theirs) {
    if (ours == theirs) return ours;
    final out = StringBuffer();
    for (final block in blocks(ours, theirs)) {
      switch (block) {
        case SameBlock(:final text):
          out.write(text);
        case DifferentBlock(:final mine, :final theirs):
          out.write(mine);
          if (mine.isNotEmpty && theirs.isNotEmpty && !mine.endsWith('\n')) out.write('\n');
          out.write(theirs);
      }
    }
    return out.toString();
  }

  /// [mine] and [theirs] compared line by line.
  static List<DiffBlock> blocks(String mine, String theirs) {
    final (before: a, after: b, :hunks) = TokenDiff.diffTexts(mine, theirs, DiffGranularity.lines);
    final out = <DiffBlock>[];
    var ai = 0;
    for (final hunk in hunks) {
      if (hunk.oldStart > ai) out.add(SameBlock(a.sublist(ai, hunk.oldStart).join()));
      out.add(DifferentBlock(
          mine: a.sublist(hunk.oldStart, hunk.oldEnd).join(), theirs: b.sublist(hunk.newStart, hunk.newEnd).join()));
      ai = hunk.oldEnd;
    }
    if (ai < a.length) out.add(SameBlock(a.sublist(ai).join()));
    return out;
  }

  // MARK: Edits

  /// The changes turning [before] into [after] as UTF-16 edits in [before]'s coordinates, ascending and
  /// non-overlapping. Applying them from last to first gives [after]. Lets the editor apply a note
  /// that changed elsewhere without moving the caret through untouched text.
  static List<TextEdit> edits(String before, String after) {
    if (before == after) return const [];
    final (before: a, after: b, :hunks) = TokenDiff.diffTexts(before, after, DiffGranularity.words);
    final offsets = List.filled(a.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      offsets[i + 1] = offsets[i] + a[i].length;
    }
    return [
      for (final hunk in hunks)
        TextEdit(SourceRange(offsets[hunk.oldStart], offsets[hunk.oldEnd]),
            b.sublist(hunk.newStart, hunk.newEnd).join()),
    ];
  }
}

/// One side's hunk against the base.
final class _Change {
  _Change(this.side, this.hunk);

  final MergeSide side;
  final DiffHunk hunk;

  int get start => hunk.oldStart;
  int get end => hunk.oldEnd;
  bool get isInsertion => start == end;

  /// Both sides changed the same base tokens, or inserted at the same place, or one inserted
  /// strictly inside what the other replaced.
  bool conflictsWith(_Change other) {
    if (side == other.side) return false;
    return switch ((isInsertion, other.isInsertion)) {
      (false, false) => start < other.end && other.start < end,
      (true, true) => start == other.start,
      (true, false) => other.start < start && start < other.end,
      (false, true) => start < other.start && other.start < end,
    };
  }
}

/// Changes that conflict with each other, and the base tokens they span.
final class _Group {
  _Group(this.changes)
      : start = changes.map((c) => c.start).reduce((x, y) => x < y ? x : y),
        end = changes.map((c) => c.end).reduce((x, y) => x > y ? x : y);

  final List<_Change> changes;
  final int start, end;
}
