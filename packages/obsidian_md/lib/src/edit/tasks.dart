import '../chars.dart';
import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';
import 'line_rewriter.dart';

/// Checkbox on/off. List items without a box get one; plain lines become `- [ ] `.
EditResult? toggleTask(EditSource src, SourceRange sel) => _rewrite(src, sel, (p, line) {
  final task = p.task;
  if (task != null) return _setState(p, line, task == 'x' || task == 'X' ? ' ' : 'x');
  return _addBox(p, line, ' ');
});

/// `[ ]` → `[/]` → `[x]` → `[-]` → `[ ]`; other states go back to `[ ]`. Task lines only.
EditResult? cycleTask(EditSource src, SourceRange sel) => _rewrite(src, sel, (p, line) {
  final task = p.task;
  if (task == null) return null;
  const order = [' ', '/', 'x', '-'];
  final i = order.indexOf(task == 'X' ? 'x' : task);
  return _setState(p, line, i < 0 ? ' ' : order[(i + 1) % order.length]);
});

EditResult? setTaskState(String state, EditSource src, SourceRange sel) =>
    _rewrite(src, sel, (p, line) => p.task != null ? _setState(p, line, state) : _addBox(p, line, state));

EditResult? _rewrite(EditSource src, SourceRange sel, String? Function(LinePrefix p, String line) transform) {
  final (first, last) = src.lineSpan(sel);
  final rw = LineRewriter(src, first, last);
  for (var i = 0; i < rw.newLines.length; i++) {
    final line = rw.newLines[i];
    if (isBlankLine(line) && rw.newLines.length > 1) continue;
    if (src.isVerbatim(src.lineRange(first + i).start)) continue; // a code block's own text
    final next = transform(LinePrefix.parse(line), line);
    if (next != null) rw.newLines[i] = next;
  }
  return rw.changed ? rw.result(sel) : null;
}

String? _setState(LinePrefix p, String line, String state) {
  final at = p.nest.length + p.markerText.length + 1;
  final width = at < line.length && isLeadSurrogate(line.codeUnitAt(at)) ? 2 : 1;
  final old = line.substring(at, (at + width).clamp(at, line.length));
  if (old == state) return null;
  return line.replaceRange(at, at + old.length, state);
}

String _addBox(LinePrefix p, String line, String state) {
  final box = '[$state] ';
  if (p.isListItem) {
    final m = p.markerText;
    final marker = m.endsWith(' ') || m.endsWith('\t') ? m : '$m ';
    return '${p.nest}$marker$box${p.content(line)}';
  }
  return '${p.nest}- $box${p.content(line)}';
}
