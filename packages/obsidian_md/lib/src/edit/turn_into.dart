import '../blocks/source_block.dart';
import '../metadata/extract.dart' show calloutTitle;
import '../source_range.dart';
import 'edit_command.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';
import 'line_rewriter.dart';
import 'lists.dart';

/// "Turn into" and the block-type buttons. Choosing the type a block already has turns it
/// back into a paragraph.
EditResult? turnInto(BlockType type, EditSource src, SourceRange sel) {
  final fence = src.fenceAt(sel.start);
  if (fence != null) return _convertFenced(fence, type, src, sel);
  return switch (type.kind) {
    BlockTypeKind.quote => _toggleQuote(src, sel),
    BlockTypeKind.callout => _toCallout(type.name!, src, sel),
    BlockTypeKind.codeBlock || BlockTypeKind.mathBlock => _wrapInFence(type, src, sel),
    _ => _convertLines(type, src, sel),
  };
}

// Line types: paragraph, headings, lists.

EditResult? _convertLines(BlockType type, EditSource src, SourceRange sel) {
  final (first, last) = src.lineSpan(sel);
  final (lo, hi) = type.isList ? listRegion(src, first, last) : (first, last);
  final rw = LineRewriter(src, lo, hi);
  final nonBlank = [
    for (var i = first - lo; i <= last - lo; i++)
      // A code block among the lines stays as it is.
      if (!isBlankLine(rw.newLines[i]) && !src.isVerbatim(src.lineRange(lo + i).start)) i,
  ];
  final alreadyAll =
      nonBlank.isNotEmpty && nonBlank.every((i) => lineTypeOf(LinePrefix.parse(rw.newLines[i])) == type);
  final target = alreadyAll ? BlockType.paragraph : type;
  for (final i in nonBlank) {
    final line = rw.newLines[i];
    final p = LinePrefix.parse(line);
    final content = p.content(line);
    final flat = p.quote.isEmpty ? '' : '${p.indent}${p.quote}';
    rw.newLines[i] = switch (target.kind) {
      BlockTypeKind.paragraph => '$flat$content',
      BlockTypeKind.heading => '$flat${'#' * target.level.clamp(1, 6)} $content',
      BlockTypeKind.bulletList => '${p.nest}${_bullet(p)}$content',
      BlockTypeKind.numberedList => '${p.nest}1. $content',
      BlockTypeKind.taskList => '${p.nest}${_bullet(p)}[${p.task ?? ' '}] $content',
      _ => line,
    };
  }
  if (target.kind == BlockTypeKind.numberedList) renumberOrderedLists(rw.newLines);
  return rw.changed ? rw.result(sel) : null;
}

String _bullet(LinePrefix p) {
  final m = p.marker;
  return m != null && !m.isOrdered ? m.text() : '- ';
}

/// The type a line's prefix makes it (a heading, a list, a task); null for plain text.
BlockType? lineTypeOf(LinePrefix p) {
  if (p.heading > 0) return BlockType.heading(p.heading);
  final m = p.marker;
  if (m == null) return null;
  if (p.task != null) return BlockType.taskList;
  return m.isOrdered ? BlockType.numberedList : BlockType.bulletList;
}

// Quotes and callouts.

/// The run of quoted lines around [line]: `(first, last)`, or null outside a quote.
(int, int)? quoteRun(EditSource src, int line) {
  bool quoted(int l) => !src.isBlank(l) && src.blockOfLine(l).quoteLevel > 0;
  if (!quoted(line)) return null;
  var first = line, last = line;
  while (first > 0 && quoted(first - 1)) {
    first--;
  }
  while (last + 1 < src.lineCount && quoted(last + 1)) {
    last++;
  }
  return (first, last);
}

EditResult? _toggleQuote(EditSource src, SourceRange sel) {
  final run = quoteRun(src, src.line(sel.start));
  if (run != null) return _unquote(run, src, sel);
  final (first, last) = src.lineSpan(sel);
  final rw = LineRewriter(src, first, last);
  for (var i = 0; i < rw.newLines.length; i++) {
    final line = rw.newLines[i];
    rw.newLines[i] = line.trim().isEmpty ? '>' : '> $line';
  }
  return rw.result(sel);
}

/// Removes one quote level from a quote or callout; a callout header becomes its title.
EditResult _unquote((int, int) run, EditSource src, SourceRange sel) {
  final (first, last) = run;
  final out = <String>[];
  final map = <int, int>{};
  for (var l = first; l <= last; l++) {
    var stripped = _removeQuoteLevel(src.lineText(l));
    final block = src.blockOfLine(l);
    if (l == first && block.kind == BlockKind.calloutHeader) {
      final title = _calloutTitleText(src, l);
      if (title.isEmpty) continue;
      stripped = title;
    }
    map[l] = out.length;
    out.add(stripped);
  }
  return replaceLines(src, first, last, out, map, sel);
}

String _calloutTitleText(EditSource src, int l) {
  final block = src.blockOfLine(l);
  final start = src.lineRange(l).start;
  return src.str(calloutTitle(src.text, start + block.prefixLength, start + block.contentEnd));
}

String _removeQuoteLevel(String line) {
  final p = LinePrefix.parse(line);
  if (p.quote.isEmpty) return line;
  var rest = line.substring(p.indent.length + 1); // after `>`
  if (rest.startsWith(' ')) rest = rest.substring(1);
  return '${p.indent}$rest';
}

EditResult? _toCallout(String kind, EditSource src, SourceRange sel) {
  final run = quoteRun(src, src.line(sel.start));
  if (run != null) {
    final header = run.$1;
    final block = src.blockOfLine(header);
    if (block.kind == BlockKind.calloutHeader) {
      if (block.calloutType == kind.toLowerCase()) return _unquote(run, src, sel);
      // Change the type in `> [!type]`.
      final line = src.lineText(header);
      final open = line.indexOf('[!');
      final close = open < 0 ? -1 : line.indexOf(']', open + 2);
      if (close < 0) return null;
      final at = src.lineRange(header).start;
      final r = SourceRange(at + open + 2, at + close);
      final delta = kind.length - r.length;
      final caret = sel.start > r.start ? sel.start + delta : sel.start;
      return EditResult.replacing(r, kind, SourceRange(caret, caret + sel.length));
    }
    // A plain quote becomes a callout: add a header line.
    final p = LinePrefix.parse(src.lineText(header));
    final head = '${p.indent}> [!$kind]\n';
    final at = src.lineRange(header).start;
    return EditResult.replacing(
      SourceRange.at(at),
      head,
      SourceRange(sel.start + head.length, sel.end + head.length),
    );
  }
  final (first, last) = src.lineSpan(sel);
  final out = ['> [!$kind]'];
  final map = <int, int>{};
  for (var l = first; l <= last; l++) {
    final line = src.lineText(l);
    map[l] = out.length;
    out.add(line.trim().isEmpty ? '>' : '> $line');
  }
  return replaceLines(src, first, last, out, map, sel);
}

// Code and math.

(String, String) _fences(BlockType type) =>
    type.kind == BlockTypeKind.codeBlock ? ('```${type.name ?? ''}', '```') : (r'$$', r'$$');

EditResult _wrapInFence(BlockType type, EditSource src, SourceRange sel) {
  final (first, last) = src.lineSpan(sel);
  final (open, close) = _fences(type);
  final out = [open];
  final map = <int, int>{};
  for (var l = first; l <= last; l++) {
    map[l] = out.length;
    out.add(src.lineText(l));
  }
  out.add(close);
  return replaceLines(src, first, last, out, map, sel, raw: true);
}

EditResult? _convertFenced((int, int, bool) fence, BlockType type, EditSource src, SourceRange sel) {
  final (first, last, closed) = fence;
  final block = src.blockOfLine(first);
  final lastContent = closed ? last - 1 : last;
  final content = [for (var l = first + 1; l <= lastContent; l++) l];
  final isMath = block.kind == BlockKind.math;
  final currentLanguage = isMath ? null : (block.language ?? '');

  if (type.kind == BlockTypeKind.codeBlock && !isMath) {
    final language = type.name ?? '';
    if (language == currentLanguage) return _unwrapFence(first, last, content, src, sel);
    // Change the language on the opening fence.
    final openLine = src.lineText(first);
    final p = LinePrefix.parse(openLine);
    final after = p.content(openLine);
    final fenceChar = after.isEmpty ? '`' : after[0];
    var n = 0;
    while (n < after.length && after[n] == fenceChar) {
      n++;
    }
    final r = src.lineRange(first);
    final newLine = '${p.indent}${p.quote}${after.substring(0, n)}$language';
    final delta = newLine.length - r.length;
    final caret = sel.start > r.end
        ? sel.start + delta
        : (sel.start < r.start + newLine.length ? sel.start : r.start + newLine.length);
    return EditResult.replacing(r, newLine, SourceRange.at(caret));
  }
  if (type.kind == BlockTypeKind.mathBlock && isMath) {
    return _unwrapFence(first, last, content, src, sel);
  }
  if (type.kind == BlockTypeKind.codeBlock || type.kind == BlockTypeKind.mathBlock) {
    final (open, close) = _fences(type);
    final out = [open];
    final map = <int, int>{};
    for (final l in content) {
      map[l] = out.length;
      out.add(src.lineText(l));
    }
    out.add(close);
    return replaceLines(src, first, last, out, map, sel, raw: true);
  }
  // Unwrap, then convert the plain lines.
  final unwrapped = _unwrapFence(first, last, content, src, sel);
  if (type.kind == BlockTypeKind.paragraph) return unwrapped;
  final text = unwrapped.applyTo(src.text);
  final converted = turnInto(type, EditSource(text), unwrapped.selection);
  if (converted == null) return unwrapped;
  return EditResult.replacing(SourceRange(0, src.length), converted.applyTo(text), converted.selection);
}

EditResult _unwrapFence(int first, int last, List<int> content, EditSource src, SourceRange sel) {
  final out = <String>[];
  final map = <int, int>{};
  for (final l in content) {
    map[l] = out.length;
    out.add(src.lineText(l));
  }
  if (out.isEmpty) out.add('');
  return replaceLines(src, first, last, out, map, sel, raw: true);
}

/// Replaces lines `first…last` with [lines], mapping the selection through [lineMap] (old line
/// → new line). Unmapped lines (removed fences, headers) map to the start of the next mapped
/// line. With [raw], offsets in a line keep their column; otherwise prefixes are accounted for.
EditResult replaceLines(
  EditSource src,
  int first,
  int last,
  List<String> lines,
  Map<int, int> lineMap,
  SourceRange sel, {
  bool raw = false,
}) {
  // Removing every line (a callout that was only its title-less header) leaves one empty line.
  final out = lines.isEmpty ? const [''] : lines;
  final start = src.lineRange(first).start, end = src.lineRange(last).end;
  final replacement = out.join('\n');
  final newStarts = <int>[];
  var acc = start;
  for (final line in out) {
    newStarts.add(acc);
    acc += line.length + 1;
  }
  int map(int o) {
    if (o < start) return o;
    if (o > end) return o + replacement.length - (end - start);
    final l = src.line(o);
    final ni = lineMap[l];
    if (ni == null) {
      final later = lineMap.keys.where((k) => k > l).toList()..sort();
      return newStarts[later.isEmpty ? out.length - 1 : lineMap[later.first]!];
    }
    final oldLine = src.lineText(l), newLine = out[ni];
    var off = o - src.lineRange(l).start;
    if (!raw) {
      final oldP = LinePrefix.parse(oldLine).length, newP = LinePrefix.parse(newLine).length;
      off = off >= oldP ? off + newP - oldP : (off < newP ? off : newP);
    }
    return newStarts[ni] + off.clamp(0, newLine.length);
  }

  final lo = map(sel.start), hi = sel.length == 0 ? lo : map(sel.end);
  return EditResult.replacing(SourceRange(start, end), replacement, SourceRange(lo, hi < lo ? lo : hi));
}
