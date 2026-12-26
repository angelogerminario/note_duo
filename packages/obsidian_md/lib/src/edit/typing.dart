import '../blocks/source_block.dart';
import '../source_range.dart';
import 'edit_command.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';

// Smart pairing while typing, and smart backspace.

const _wrapPairs = {
  '(': ')',
  '[': ']',
  '{': '}',
  '"': '"',
  '`': '`',
  '*': '*',
  '_': '_',
  '~': '~',
  '=': '=',
  r'$': r'$',
};
const _closers = {')', ']', '}', '"', '`'};

/// Whether the caret sits in fenced or indented code, below its first line.
bool _inCode(EditSource src, int offset) {
  final l = src.line(offset);
  final b = src.blockAtLine(l);
  return src.blocks[b].kind == BlockKind.code && src.blockLines[b] != l;
}

EditResult? typed(String s, EditSource src, SourceRange sel, EditorSettings settings) {
  final divider = _dividerUnderText(s, src, sel);
  if (divider != null) return divider;
  final box = _taskBox(s, src, sel);
  if (box != null) return box;
  if (!settings.autoPair || s.length != 1) return null;
  final inCode = _inCode(src, sel.start);

  // Wrap a selection: `(sel)`, `**sel**` (type `*` twice), `==sel==`…
  final close = _wrapPairs[s];
  if (sel.length > 0 && close != null) {
    if (inCode && !'([{"'.contains(s)) return null;
    return EditResult([
      TextEdit(SourceRange.at(sel.start), s),
      TextEdit(SourceRange.at(sel.end), close),
    ], SourceRange(sel.start + 1, sel.end + 1));
  }
  if (sel.length > 0) return null;
  final caret = sel.start;
  final prev = src.charAt(caret - 1), next = src.charAt(caret);

  // Type over an auto-inserted closer.
  if (_closers.contains(s) && next == s) return EditResult(const [], SourceRange.at(caret + 1));
  final nextAllowsPair = next == null || ' \t\n\r)]}.,;:!?'.contains(next);
  EditResult pair(String text) =>
      EditResult.replacing(SourceRange.at(caret), text, SourceRange.at(caret + 1));
  switch (s) {
    case '(' || '[' || '{':
      return nextAllowsPair ? pair('$s${_wrapPairs[s]}') : null;
    case '"':
      final prevOk = prev == null || ' \t\n([{'.contains(prev);
      return nextAllowsPair && prevOk ? pair('""') : null;
    case '`':
      // ``` builds up naturally: ` → `|`, ` → ``| (type-over), ` → ```| (no pair after `).
      return !inCode && prev != '`' && nextAllowsPair ? pair('``') : null;
  }
  return null;
}

/// The third `-` of `---` typed right under a line of text: a blank line goes in between.
/// We show a divider either way, but Obsidian would turn the text above into a heading.
EditResult? _dividerUnderText(String s, EditSource src, SourceRange sel) {
  if (s != '-' || sel.length > 0) return null;
  final l = src.line(sel.start);
  final r = src.lineRange(l);
  if (l == 0 || sel.start != r.end || src.str(r) != '--') return null;
  if (src.isBlank(l - 1) || src.blockOfLine(l - 1).kind != BlockKind.paragraph) return null;
  return EditResult.replacing(r, '\n---', SourceRange.at(r.start + 4));
}

/// Typing a task's box with pairing on: `- [‸]` + ` ` gives `- [ ]‸`, and the `]` typed next
/// is swallowed. The line turns into a task as the state goes in, and the editor shows the
/// box as a widget the caret can't sit in, so the caret goes past it (Obsidian types over).
EditResult? _taskBox(String s, EditSource src, SourceRange sel) {
  if (sel.length > 0 || s.length != 1 || s == '\n' || s == '\r') return null;
  final caret = sel.start;
  final r = src.lineRange(src.line(caret));
  final before = src.text.substring(r.start, caret);
  final p = LinePrefix.parse(before);
  if (s == ']') {
    // `- [ ]‸` at the end of the line: the box was closed for the user.
    final boxed = p.isListItem && p.task != null && p.length == before.length && before.endsWith(']');
    return boxed && caret == r.end ? EditResult(const [], SourceRange.at(caret)) : null;
  }
  final open = p.isListItem && p.task == null && p.length == before.length - 1 && before.endsWith('[');
  if (!open || src.charAt(caret) != ']') return null;
  return EditResult.replacing(SourceRange.at(caret), s, SourceRange.at(caret + 2));
}

EditResult? backspace(EditSource src, SourceRange sel) {
  if (sel.length > 0 || sel.start == 0) return null;
  final caret = sel.start;
  final prev = src.charAt(caret - 1), next = src.charAt(caret);
  if (prev != null && next != null && const {'()', '[]', '{}', '""', '``'}.contains('$prev$next')) {
    return EditResult.replacing(SourceRange(caret - 1, caret + 1), '', SourceRange.at(caret - 1));
  }
  // At the start of a list item, heading or quote line: remove the syntax first.
  final l = src.line(caret);
  final lr = src.lineRange(l);
  if (caret == lr.start) {
    final joined = _backspaceAtLineStart(src, l, sel);
    if (joined != null) return joined;
  }
  final p = LinePrefix.parse(src.lineText(l));
  if (p.length == 0 || caret != lr.start + p.length) return null;
  if (p.isListItem) {
    final r = SourceRange(lr.start + p.nest.length, lr.start + p.length);
    return EditResult.replacing(r, '', SourceRange.at(r.start));
  }
  if (p.heading > 0) {
    final r = SourceRange(caret - p.headingText.length, caret);
    return EditResult.replacing(r, '', SourceRange.at(r.start));
  }
  if (p.quote.isNotEmpty) {
    // Drop the last quote level.
    var q = p.quote.trimRight();
    if (q.endsWith('>')) q = q.substring(0, q.length - 1);
    q = q.trimRight();
    final kept = q.isEmpty ? '' : '$q ';
    final r = SourceRange(
      lr.start + p.indent.length,
      lr.start + p.indent.length + p.quote.length + p.listIndent.length,
    );
    return EditResult.replacing(r, kept, SourceRange.at(r.start + kept.length));
  }
  return null;
}

/// Backspace at the very start of line [l] next to a whole block or a divider: never break a fence
/// or a table.
EditResult? _backspaceAtLineStart(EditSource src, int l, SourceRange sel) {
  if (l == 0) return null;
  final b = src.blockAtLine(l);
  final block = src.blocks[b];
  if (block.kind.isWhole && src.blockLines[b] == l) {
    return EditResult(const [], sel); // the opening fence stays on its own line
  }
  final pb = src.blockAtLine(l - 1);
  final prev = src.blocks[pb];
  if (pb == b) return null;
  final above = src.lineRange(l - 1);
  if (prev.kind == BlockKind.rule) {
    return EditResult.replacing(
      SourceRange(above.start, src.lineRange(l).start),
      '',
      SourceRange.at(above.start),
    );
  }
  if (!prev.kind.isWhole) return null;
  if (!src.isBlank(l)) return EditResult(const [], SourceRange.at(above.end));
  return EditResult.replacing(SourceRange(above.end, src.lineRange(l).end), '', SourceRange.at(above.end));
}
