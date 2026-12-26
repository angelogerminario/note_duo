part of 'split.dart';

// Whole blocks: code (fenced and indented), math, comments, HTML and tables. Fences, math and
// tables also live inside quotes and callouts, with the quote markers on every line.

final _fenceOpen = RegExp(r'^[ \t]*(`{3,}|~{3,})(.*)$');
final _fenceClose = RegExp(r'^[ \t]*(`{3,}|~{3,})[ \t]*$');
final _htmlStart = RegExp(r'^[ \t]{0,3}(?:<!--|</?([A-Za-z][A-Za-z0-9]*)(?:[ \t>]|/>|$))');

/// Tags that start an HTML block (the rest of the line and the lines up to a blank one).
const htmlBlockTags = {
  'details',
  'summary',
  'div',
  'p',
  'center',
  'figure',
  'figcaption',
  'aside',
  'section',
  'table',
  'thead',
  'tbody',
  'tr',
  'td',
  'th',
};

extension on _Splitter {
  int? _wholeAt(int i) {
    final line = lines[i];
    final (level, _) = readQuoteMarkers(text, line.start, line.contentEnd);
    if (level > 0) return _fence(i, level) ?? _math(i, level) ?? _table(i, level);
    return _indentedCode(i) ?? _fence(i, 0) ?? _math(i, 0) ?? _comment(i) ?? _html(i) ?? _table(i, 0);
  }

  int? _fence(int i, int level) {
    final open = _fenceOpen.firstMatch(inner(i, level)!);
    if (open == null) return null;
    final fence = open[1]!;
    final info = open[2]!.trim();
    if (fence[0] == '`' && info.contains('`')) return null;
    final language = info.isEmpty ? null : unescapeMarkdown(info.split(RegExp(r'\s+')).first);
    if (_unclosed(fence[0], fence.length, i, level)) {
      return _whole(BlockKind.code, i, i, language: language, closed: false, quoteLevel: level);
    }
    var j = i + 1;
    for (; _has(j); j++) {
      final t = inner(j, level);
      if (t == null) break;
      final close = _fenceClose.firstMatch(t);
      if (close != null && close[1]![0] == fence[0] && close[1]!.length >= fence.length) {
        return _whole(BlockKind.code, i, j, language: language, quoteLevel: level);
      }
    }
    _noEnd[(fence[0], level)] = (length: fence.length, until: j);
    return _whole(BlockKind.code, i, i, language: language, closed: false, quoteLevel: level);
  }

  /// Whether the search from an opener above has already found no end for one like it on line [i].
  bool _unclosed(String mark, int length, int i, int level) {
    final seen = _noEnd[(mark, level)];
    return seen != null && i < seen.until && length >= seen.length;
  }

  int? _math(int i, int level) {
    final t = inner(i, level)!.trim();
    if (!t.startsWith(r'$$')) return null;
    if (t.length >= 4 && t.endsWith(r'$$')) return _whole(BlockKind.math, i, i, quoteLevel: level);
    if (_unclosed(r'$$', 2, i, level)) return null;
    var j = i + 1;
    for (; _has(j); j++) {
      final u = inner(j, level);
      if (u == null) break;
      if (u.trimRight().endsWith(r'$$')) return _whole(BlockKind.math, i, j, quoteLevel: level);
    }
    _noEnd[(r'$$', level)] = (length: 2, until: j);
    return null;
  }

  int? _comment(int i) {
    final t = lineText(i).trim();
    if (!t.startsWith('%%')) return null;
    if (t.indexOf('%%', 2) >= 0) return _whole(BlockKind.comment, i, i);
    for (var j = i + 1; _has(j); j++) {
      if (lineText(j).contains('%%')) return _whole(BlockKind.comment, i, j);
    }
    return null;
  }

  int? _table(int i, int level) {
    if (!_has(i + 1)) return null;
    final header = inner(i, level)!;
    final delimiter = inner(i + 1, level);
    if (delimiter == null || columnsOf(_leading(header)) > 3) return null;
    if (!isTableStart(header, delimiter)) return null;
    var last = i + 1;
    while (_has(last + 1)) {
      final row = inner(last + 1, level);
      if (row == null || row.trim().isEmpty || !row.contains('|')) break;
      last++;
    }
    return _whole(BlockKind.table, i, last, quoteLevel: level);
  }

  int? _html(int i) {
    final m = _htmlStart.firstMatch(lineText(i));
    if (m == null) return null;
    final tag = m[1];
    if (tag != null && !htmlBlockTags.contains(tag.toLowerCase())) return null;
    var last = i;
    while (_has(last + 1) && lineText(last + 1).trim().isNotEmpty) {
      last++;
    }
    return _whole(BlockKind.html, i, last);
  }

  /// 4+ columns of indent past the text of the open list item it is in (past the margin
  /// outside one), not right under text (it can't interrupt a paragraph: the line continues
  /// it); runs over blank lines to the last line indented as far.
  int? _indentedCode(int i) {
    final t = lineText(i);
    if (t.trim().isEmpty) return null;
    final base = _itemColumnAt(columnsOf(_leading(t)));
    if (columnsOf(_leading(t)) < base + 4) return null;
    if (blocks.isNotEmpty && _continuedByIndent.contains(blocks.last.kind)) return null;
    var last = i;
    for (var j = i + 1; _has(j); j++) {
      final u = lineText(j);
      if (u.trim().isEmpty) continue;
      if (columnsOf(_leading(u)) < base + 4) break;
      last = j;
    }
    return _whole(BlockKind.code, i, last);
  }
}

/// Blocks an indented line continues instead of starting code.
const _continuedByIndent = {
  BlockKind.paragraph,
  BlockKind.quote,
  BlockKind.calloutHeader,
  BlockKind.bullet,
  BlockKind.ordered,
  BlockKind.task,
  BlockKind.footnote,
};

String _leading(String t) => t.substring(0, skipSpaces(t, 0));
