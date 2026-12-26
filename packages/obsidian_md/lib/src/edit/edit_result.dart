import '../source_range.dart';

/// Replace [range] (UTF-16) of the note's text with [replacement].
final class TextEdit {
  const TextEdit(this.range, this.replacement);

  final SourceRange range;
  final String replacement;

  @override
  bool operator ==(Object other) =>
      other is TextEdit && other.range == range && other.replacement == replacement;

  @override
  int get hashCode => Object.hash(range, replacement);

  @override
  String toString() => 'TextEdit($range, "${replacement.replaceAll('\n', r'\n')}")';
}

enum PendingKind {
  /// Create a drawing file, then insert `![[path]]` with `EditEngine.insertEmbed`.
  createDrawing,

  /// Pick an image, save it as an attachment, then insert it like a drawing.
  pickImage,

  /// Take a photo with the camera, save it as an attachment, then insert it like an image.
  takePhoto,

  /// Create a canvas file, insert `![[it.canvas]]`, then open it.
  createCanvas,

  /// Let the user pick a canvas of the vault, then insert it.
  pickCanvas,
}

/// Something the host does after applying an edit (UI or I/O the core can't do), at [offset]
/// in the new text.
final class PendingAction {
  const PendingAction(this.kind, this.offset);

  final PendingKind kind;
  final int offset;

  @override
  bool operator ==(Object other) => other is PendingAction && other.kind == kind && other.offset == offset;

  @override
  int get hashCode => Object.hash(kind, offset);

  @override
  String toString() => 'PendingAction(${kind.name} at $offset)';
}

/// What a command does: non-overlapping [edits] (any order) and the [selection] in the new
/// text. Commands return these instead of mutating, so they are pure and testable.
final class EditResult {
  const EditResult(this.edits, this.selection, [this.pending]);

  /// One replacement.
  EditResult.replacing(SourceRange range, String replacement, this.selection, [this.pending])
    : edits = [TextEdit(range, replacement)];

  final List<TextEdit> edits;
  final SourceRange selection;
  final PendingAction? pending;

  /// The edits applied to [text], the text the command ran on (back to front).
  String applyTo(String text) {
    final sorted = [...edits]..sort((a, b) => b.range.start.compareTo(a.range.start));
    var out = text;
    for (final e in sorted) {
      if (e.range.start < 0 || e.range.end > out.length) continue;
      out = out.replaceRange(e.range.start, e.range.end, e.replacement);
    }
    return out;
  }

  /// The smallest single edit doing the same as all [edits] (for one undo step / one
  /// editor transaction). [text] is the text the command ran on.
  TextEdit? coalesced(String text) {
    if (edits.isEmpty) return null;
    var lo = edits.first.range.start, hi = edits.first.range.end;
    for (final e in edits) {
      if (e.range.start < lo) lo = e.range.start;
      if (e.range.end > hi) hi = e.range.end;
    }
    final next = applyTo(text);
    final newHi = hi + next.length - text.length;
    return TextEdit(SourceRange(lo, hi), next.substring(lo, newHi < lo ? lo : newHi));
  }

  @override
  bool operator ==(Object other) =>
      other is EditResult &&
      other.selection == selection &&
      other.pending == pending &&
      other.edits.length == edits.length &&
      Iterable<int>.generate(edits.length).every((i) => other.edits[i] == edits[i]);

  @override
  int get hashCode => Object.hash(Object.hashAll(edits), selection, pending);

  @override
  String toString() => 'EditResult($edits, $selection${pending == null ? '' : ', $pending'})';
}
