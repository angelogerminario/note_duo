import 'package:flutter/widgets.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import 'changed_text.dart';
import 'git_words.dart';
import 'history_timeline.dart';

/// A row of a note in the history: a line, or a stretch nothing changed in.
@immutable
sealed class NoteRow {
  const NoteRow();
}

final class LineRow extends NoteRow {
  const LineRow(this.line, {required this.raw});
  final ChangedLine line;
  final bool raw;
}

/// [count] lines from [from] on that both versions have.
final class FoldRow extends NoteRow {
  const FoldRow(this.from, this.count);
  final int from, count;
}

/// Lines kept around a change, and the shortest stretch worth folding.
const _around = 3, _leastFolded = 8;

/// [changes] as rows: with [marks], what came and went in its place, the long stretches between
/// folded but for the [open] ones (by their first line); without, the note as it was then.
List<NoteRow> noteRows(TextChanges changes, {required bool marks, Set<int> open = const {}}) {
  final lines = changes.lines, raw = rawLines(lines);
  if (!marks) {
    return [
      for (final (i, line) in lines.indexed)
        if (line.after case final marker?)
          LineRow(
            ChangedLine(
              TextChangeKind.same,
              before: marker,
              after: marker,
              pieces: [
                for (final piece in line.side(after: true)!.pieces)
                  ChangePiece(TextChangeKind.same, piece.text),
              ],
            ),
            raw: raw[i],
          ),
    ];
  }
  final out = <NoteRow>[];
  void add(int from, int to) {
    for (var i = from; i < to; i++) {
      out.add(LineRow(lines[i], raw: raw[i]));
    }
  }

  for (var i = 0; i < lines.length;) {
    if (lines[i].kind != TextChangeKind.same) {
      add(i, ++i);
      continue;
    }
    var end = i;
    while (end < lines.length && lines[end].kind == TextChangeKind.same) {
      end++;
    }
    // A note nothing changed in is shown whole.
    final whole = i == 0 && end == lines.length;
    final from = i == 0 ? 0 : i + _around, to = end == lines.length ? end : end - _around;
    if (whole || to - from < _leastFolded || open.contains(from)) {
      add(i, end);
    } else {
      add(i, from);
      out.add(FoldRow(from, to - from));
      add(to, end);
    }
    i = end;
  }
  return out;
}

/// "6 words added, 2 removed", or what else there is to say of a step.
String amountWords(ChangeAmount amount) => switch (amount) {
  (added: 0, removed: 0, :final other) => other ? 'Only marks or spacing changed' : 'Nothing changed',
  (:final added, removed: 0, other: _) => '$added ${added == 1 ? 'word' : 'words'} added',
  (added: 0, :final removed, other: _) => '$removed ${removed == 1 ? 'word' : 'words'} removed',
  (:final added, :final removed, other: _) =>
    '$added ${added == 1 ? 'word' : 'words'} added, $removed removed',
};

/// A step's note, scrolling; the words that came green and underlined, those that went red and
/// struck through ([marks]). While the next step is read, the last one's stays, faded.
class VersionNote extends StatefulWidget {
  const VersionNote({super.key, required this.shown, required this.loading, required this.marks});

  final ShownVersion? shown;
  final bool loading, marks;

  @override
  State<VersionNote> createState() => _VersionNoteState();
}

class _VersionNoteState extends State<VersionNote> {
  final _scroll = ScrollController();

  /// The stretches opened, of the version on the page.
  final _open = <int>{};
  late List<NoteRow> _rows = _make();

  List<NoteRow> _make() => switch (widget.shown?.changes) {
    final changes? => noteRows(changes, marks: widget.marks, open: _open),
    null => const [],
  };

  @override
  void didUpdateWidget(VersionNote old) {
    super.didUpdateWidget(old);
    if (widget.shown == old.shown && widget.marks == old.marks) return;
    if (widget.shown != old.shown) _open.clear();
    _rows = _make();
    if (_scroll.hasClients) _scroll.jumpTo(0); // its changes are near the top, the rest folded
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding, shown = widget.shown;
    final muted = context.text.mutedSm;
    Widget say(Widget child) => Align(
      alignment: AlignmentDirectional.topStart,
      child: Padding(padding: EdgeInsets.all(pad), child: child),
    );
    if (shown == null) return say(const ButtonSpinner());
    if (shown.error case final error?) {
      return say(ErrorAlert(title: 'Couldn’t read this version', message: describeGitError(error)));
    }
    if (shown.changes == null) {
      return say(Text('This version isn’t text, so it can’t be shown here.', style: muted));
    }
    if (_rows.isEmpty) return say(Text('(empty)', style: muted));
    return AnimatedOpacity(
      opacity: widget.loading ? 0.5 : 1,
      duration: context.motion(Motion.light),
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.all(pad),
        itemCount: _rows.length,
        itemBuilder: (context, i) => switch (_rows[i]) {
          LineRow(:final line, :final raw) => Padding(
            padding: EdgeInsets.only(bottom: raw ? 0 : context.tokens.gap / 2),
            child: ChangedLineText(line, raw: raw),
          ),
          FoldRow(:final from, :final count) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: FButton(
              key: Key('version-fold-$from'),
              variant: .ghost,
              size: .sm,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.unfoldVertical),
              onPress: () => setState(() {
                _open.add(from);
                _rows = _make();
              }),
              child: Text('$count lines the same'),
            ),
          ),
        },
      ),
    );
  }
}
