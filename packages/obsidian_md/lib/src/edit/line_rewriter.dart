import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';

/// Rewrites lines `first…last` as one edit and maps offsets from the old text to the new.
///
/// Changes are expected in each line's prefix (its leading syntax): an offset in a line's
/// content moves by the prefix length difference; one inside the old prefix is clamped into
/// the new prefix.
final class LineRewriter {
  LineRewriter(this.src, this.first, int last)
    : oldLines = [for (var i = first; i <= last; i++) src.lineText(i)],
      separators = [for (var i = first; i <= last; i++) src.newlineAfter(i)] {
    newLines = [...oldLines];
  }

  final EditSource src;
  final int first;
  final List<String> oldLines;

  /// Line endings after each old line, kept (CRLF stays CRLF).
  final List<String> separators;
  late List<String> newLines;

  int get last => first + oldLines.length - 1;

  SourceRange get range => src.lines(first, last);

  bool get changed {
    for (var i = 0; i < oldLines.length; i++) {
      if (oldLines[i] != newLines[i]) return true;
    }
    return false;
  }

  String _sep(int i) => separators[i].isEmpty ? '\n' : separators[i];

  TextEdit get edit {
    final out = StringBuffer();
    for (var i = 0; i < newLines.length; i++) {
      out.write(newLines[i]);
      if (i < newLines.length - 1) out.write(_sep(i));
    }
    return TextEdit(range, out.toString());
  }

  /// New offset of the line start at [offset].
  int mapLineStart(int offset) {
    final r = range;
    if (offset < r.start || offset > r.end) return map(offset);
    var oldStart = r.start, newStart = r.start;
    for (var i = 0; i < oldLines.length; i++) {
      if (oldStart == offset) return newStart;
      final sep = i < oldLines.length - 1 ? _sep(i).length : 0;
      oldStart += oldLines[i].length + sep;
      newStart += newLines[i].length + sep;
    }
    return map(offset);
  }

  /// New offset for an old [offset].
  int map(int offset) {
    final r = range;
    if (offset < r.start) return offset;
    final delta = edit.replacement.length - r.length;
    if (offset > r.end) return offset + delta;
    var oldStart = r.start, newStart = r.start;
    for (var i = 0; i < oldLines.length; i++) {
      final oldLength = oldLines[i].length, newLength = newLines[i].length;
      final sep = i < oldLines.length - 1 ? _sep(i).length : 0;
      if (offset <= oldStart + oldLength || i == oldLines.length - 1) {
        final o = offset - oldStart;
        final oldP = LinePrefix.parse(oldLines[i]).length;
        final newP = LinePrefix.parse(newLines[i]).length;
        final mapped = o >= oldP ? o + newP - oldP : (o < newP ? o : newP);
        return newStart + mapped.clamp(0, newLength);
      }
      oldStart += oldLength + sep;
      newStart += newLength + sep;
    }
    return offset + delta;
  }

  EditResult result(SourceRange sel) {
    // A selection from a line start keeps covering that line's whole prefix.
    final atLineStart = sel.length > 0 && src.lineRange(src.line(sel.start)).start == sel.start;
    final lo = atLineStart ? mapLineStart(sel.start) : map(sel.start);
    final hi = sel.length == 0 ? lo : map(sel.end);
    return EditResult([edit], SourceRange(lo, hi < lo ? lo : hi));
  }
}
