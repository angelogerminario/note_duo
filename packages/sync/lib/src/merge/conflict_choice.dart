import 'text_merge.dart';

/// What to keep where two versions of a note differ.
enum ConflictKeep { mine, theirs, both }

/// The note as chosen: what both versions have, and each difference as [keep] says for its place in
/// [blocks]; both: mine, then theirs on a line of its own.
String resolvedText(List<DiffBlock> blocks, ConflictKeep Function(int block) keep) {
  final out = StringBuffer();
  for (final (i, block) in blocks.indexed) {
    switch (block) {
      case SameBlock(:final text):
        out.write(text);
      case DifferentBlock(:final mine, :final theirs):
        final kept = keep(i);
        if (kept != ConflictKeep.theirs) out.write(mine);
        if (kept == ConflictKeep.mine) continue;
        if (kept == ConflictKeep.both && mine.isNotEmpty && theirs.isNotEmpty && !_endsLine(mine)) {
          out.write('\n');
        }
        out.write(theirs);
    }
  }
  return out.toString();
}

bool _endsLine(String text) => text.endsWith('\n') || text.endsWith('\r');
