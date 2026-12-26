import 'dart:isolate';

import 'package:obsidian_md/obsidian_md.dart' show SourceRange, TextEdit;
import 'package:sync/sync.dart' show TextMerge;

/// What a document takes from its file changed elsewhere (internal EDITOR §7): the `text` it
/// becomes, the `edits` turning its own text into it (word by word, so untouched blocks and
/// the caret stay), and, when both changed the same words, the other version, kept as a
/// conflict copy (`conflict`; the note keeps its own words there).
typedef IncomingText = ({String text, List<TextEdit> edits, String? conflict});

/// [theirs] (the file now) merged into [ours] (the editor's text), both from [base] (what the
/// file held when last read or written). Without edits of its own ([ours] == [base]) the
/// document takes [theirs]. No [base] (both created the file: a sync): both, ours first.
IncomingText incomingText({required String? base, required String ours, required String theirs}) {
  if (base == null) {
    final text = TextMerge.union(ours, theirs);
    return (text: text, edits: TextMerge.edits(ours, text), conflict: null);
  }
  final merged = TextMerge.merge(base: base, ours: ours, theirs: theirs);
  return (
    text: merged.text,
    edits: TextMerge.edits(ours, merged.text),
    conflict: merged.isClean ? null : theirs,
  );
}

/// Notes from this many UTF-16 code units merge in a worker isolate (a word diff of a long
/// note shouldn't cost the UI a frame).
const int mergeInIsolateFrom = 32 * 1024;

/// [incomingText], off the UI isolate for long notes.
Future<IncomingText> incomingTextOf({
  required String? base,
  required String ours,
  required String theirs,
}) async {
  if (ours.length + theirs.length < mergeInIsolateFrom) {
    return incomingText(base: base, ours: ours, theirs: theirs);
  }
  return Isolate.run(() => incomingText(base: base, ours: ours, theirs: theirs));
}

/// Where [edits] (ascending, in the old text's offsets) put text in the new one: what to tint.
List<SourceRange> insertedRanges(List<TextEdit> edits) {
  final ranges = <SourceRange>[];
  var delta = 0;
  for (final e in edits) {
    final start = e.range.start + delta;
    if (e.replacement.isNotEmpty) ranges.add(SourceRange(start, start + e.replacement.length));
    delta += e.replacement.length - (e.range.end - e.range.start);
  }
  return ranges;
}
