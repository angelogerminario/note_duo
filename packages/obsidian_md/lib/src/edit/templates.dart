import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';
import 'slash.dart';

/// Applies a slash template on the line holding [query] (the typed `/query`, removed).
///
/// On an empty line, line templates (heading, lists, quote) turn the line into that type and
/// block templates replace it. On a line with text, line templates convert the line, block
/// templates go in as a new block after it, and inline ones (link, embed, date) go in at the
/// caret.
EditResult? insertTemplate(SlashTemplate template, SourceRange query, EditSource src) {
  final l = src.line(query.start);
  final lr = src.lineRange(l);
  if (query.start < lr.start || query.end > lr.end) return null;

  switch (template.kind) {
    case SlashKind.noteLink:
      return EditResult.replacing(query, '[[]]', SourceRange.at(query.start + 2));
    case SlashKind.embed:
      return EditResult.replacing(query, '![[]]', SourceRange.at(query.start + 3));
    case SlashKind.date:
      final iso = template.date!.iso;
      return EditResult.replacing(query, iso, SourceRange.at(query.start + iso.length));
    default:
      break;
  }

  final before = src.text.substring(lr.start, query.start);
  final rest = '$before${src.text.substring(query.end, lr.end)}';
  final p = LinePrefix.parse(rest);
  final content = p.content(rest);
  final empty = content.trim().isEmpty;
  final quoteBase = '${p.indent}${p.quote}';
  final caretInContent = before.length - p.length < 0 ? 0 : before.length - p.length;

  EditResult lineTemplate(String prefix) {
    final newLine = '$prefix$content';
    final caret =
        lr.start +
        (empty
            ? newLine.length
            : prefix.length + (caretInContent < content.length ? caretInContent : content.length));
    return EditResult.replacing(lr, newLine, SourceRange.at(caret));
  }

  switch (template.kind) {
    case SlashKind.heading:
      return lineTemplate('$quoteBase${'#' * template.level.clamp(1, 6)} ');
    case SlashKind.bulletList:
      return lineTemplate('${p.nest}- ');
    case SlashKind.numberedList:
      return lineTemplate('${p.nest}1. ');
    case SlashKind.taskList:
      return lineTemplate('${p.nest}- [ ] ');
    case SlashKind.quote:
      return lineTemplate('$quoteBase> ');
    case SlashKind.callout:
      final replacement = '$quoteBase> [!${template.name}]\n$quoteBase> ${empty ? '' : content}';
      return EditResult.replacing(lr, replacement, SourceRange.at(lr.start + replacement.length));
    default:
      break;
  }

  // Block templates: (lines, caret line, caret column (-1 = line end), selection length).
  final List<String> lines;
  var caretLine = 0, caretCol = 0, selectLength = 0;
  PendingKind? pending;
  switch (template.kind) {
    case SlashKind.divider:
      lines = ['---', ''];
      caretLine = 1;
    case SlashKind.codeBlock:
      lines = ['```${template.name ?? ''}', '', '```'];
      caretLine = 1;
    case SlashKind.mathBlock:
      lines = [r'$$', '', r'$$'];
      caretLine = 1;
    case SlashKind.mermaid:
      lines = ['```mermaid', 'graph TD', '    A[Start] --> B[End]', '```'];
      caretLine = 2;
      caretCol = -1;
    case SlashKind.table:
      lines = ['| Column 1 | Column 2 |', '| --- | --- |', '|  |  |'];
      caretCol = 2;
      selectLength = 'Column 1'.length;
    case SlashKind.drawing:
      lines = [''];
      pending = PendingKind.createDrawing;
    case SlashKind.image:
      lines = [''];
      pending = PendingKind.pickImage;
    case SlashKind.camera:
      lines = [''];
      pending = PendingKind.takePhoto;
    case SlashKind.newCanvas:
      lines = [''];
      pending = PendingKind.createCanvas;
    case SlashKind.embedCanvas:
      lines = [''];
      pending = PendingKind.pickCanvas;
    default:
      return null;
  }
  final prefixed = [for (final line in lines) '$quoteBase$line'];
  var block = prefixed.join('\n');
  var lead = '';
  if (empty) {
    // A divider or table right under a paragraph line would be misread (setext heading,
    // paragraph continuation): keep a blank line before it.
    final underText = l > 0 && !src.isBlank(l - 1);
    if (underText && (template.kind == SlashKind.divider || template.kind == SlashKind.table)) {
      lead = '\n';
    }
    if (l + 1 < src.lineCount && !src.isBlank(l + 1) && pending == null) block += '\n';
  } else {
    lead = '$rest\n\n';
  }
  var lineStart = lr.start + lead.length;
  for (var i = 0; i < caretLine; i++) {
    lineStart += prefixed[i].length + 1;
  }
  final col = caretCol < 0 ? lines[caretLine].length : caretCol;
  final caret = lineStart + quoteBase.length + col;
  return EditResult.replacing(
    lr,
    '$lead$block',
    SourceRange(caret, caret + selectLength),
    pending == null ? null : PendingAction(pending, caret),
  );
}

/// Inserts a block embed (`![[drawing.svg]]`) as its own paragraph at [offset]: blank lines
/// around it (fewer at the very start or end), a mid-line offset moving to the line's end.
/// The caret lands on the empty line after it, so typing goes on below.
EditResult insertEmbed(String embed, int offset, String text) {
  var o = offset.clamp(0, text.length);
  while (o < text.length && text.codeUnitAt(o) != 0x0A && o > 0 && text.codeUnitAt(o - 1) != 0x0A) {
    o++;
  }
  var before = 0;
  for (var i = o; i > 0 && text.codeUnitAt(i - 1) == 0x0A && before < 2; i--) {
    before++;
  }
  var after = 0;
  for (var j = o; j < text.length && text.codeUnitAt(j) == 0x0A && after < 2; j++) {
    after++;
  }
  final lead = o == 0 ? '' : '\n' * (2 - before);
  final trail = '\n' * (2 - after);
  // After the blank line that follows the embed: text typed there is a paragraph of its own.
  final caret = o + lead.length + embed.length + 2;
  return EditResult.replacing(SourceRange.at(o), '$lead$embed$trail', SourceRange.at(caret));
}
