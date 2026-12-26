/// A note as HTML, the way the editor shows it away from the caret, for the CommonMark and GFM
/// spec tests (`scripts/commonmark-check.sh`). A measuring tool: the app never uses it.
///
/// It translates, it doesn't fix: blocks group as the editor's units do (`edit/units.dart`: a
/// list item holds the lines indented to its text column, a paragraph its consecutive lines, a quote its
/// run of quoted lines) and inline nodes draw as `InlineDisplay` draws them (markers hidden,
/// an escape's backslash too; a link's URL as a tap opens it, its escapes resolved). Code shows
/// `SourceBlock.codeLines`, as `wholeDisplay` does. Only the HTML spelling is CommonMark's
/// renderer's: `<p>` in loose lists, `start` on an ordered list, an href's percent-encoding.
/// Whole blocks the editor shows as source (HTML, an unclosed fence) come out as `<pre><code>`
/// of their source. A paragraph's lines are joined as soft breaks: the editor draws each on its
/// own line (Obsidian's default too), which the spec allows as a renderer's option.
///
/// `dart run tool/spec_html.dart < note.md` prints the HTML. With `--batch`, stdin is a JSON
/// list of notes and stdout a JSON list of `{"html": …, "syntax": […]}`: `syntax` names the
/// Obsidian-only constructs met (tags, `==`, `$`, `%%`, wikilinks…), where CommonMark's
/// answer differs by design.
library;

import 'dart:convert';
import 'dart:io';

import 'package:obsidian_md/obsidian_md.dart';

part 'spec_inline.dart';

Future<void> main(List<String> args) async {
  final input = await stdin.transform(utf8.decoder).join();
  if (args.contains('--batch')) {
    final notes = (jsonDecode(input) as List).cast<String>();
    final out = [
      for (final note in notes)
        if (SpecHtml(note) case final r) {'html': r.render(), 'syntax': r.syntax.toList()..sort()},
    ];
    stdout.write(jsonEncode(out));
  } else {
    stdout.write(SpecHtml(input).render());
  }
}

sealed class _Node {}

final class _Para extends _Node {
  _Para(this.lines);
  final List<SourceBlock> lines;
}

final class _Leaf extends _Node {
  _Leaf(this.block);
  final SourceBlock block;
}

final class _Quote extends _Node {
  _Quote(this.children);
  final List<_Node> children;
}

final class _Item {
  _Item(this.head, this.children);
  final SourceBlock head;
  final List<_Node> children;
}

final class _List extends _Node {
  _List(this.first, this.items, {required this.loose});
  final SourceBlock first;
  final List<_Item> items;
  final bool loose;
}

final class SpecHtml {
  SpecHtml(this.text) : blocks = splitBlocks(text) {
    refs = LinkRefs.of(blocks);
  }

  final String text;
  final List<SourceBlock> blocks;

  /// The note's link reference definitions: the editor draws one as a dimmed line, not text.
  late final LinkRefs refs;

  /// Obsidian-only syntax met while rendering.
  final syntax = <String>{};
  final _out = StringBuffer();

  String render() {
    _blocks(_parse(0, blocks.length, 0).$1, tight: false);
    return _out.toString();
  }

  // ---- Grouping (as `edit/units.dart`) ----

  static bool _isItem(SourceBlock b) =>
      b.kind == BlockKind.bullet || b.kind == BlockKind.ordered || b.kind == BlockKind.task;

  static bool _isText(SourceBlock b) => b.kind == BlockKind.paragraph || b.kind == BlockKind.quote;

  /// A blank line, or a `>` line with nothing after it at quote level [q].
  static bool _blankAt(SourceBlock b, int q) =>
      b.kind == BlockKind.blank ||
      (b.kind == BlockKind.quote && b.quoteLevel == q && b.content.trim().isEmpty);

  /// Bullet character, or an ordered marker's delimiter: a change starts a new list.
  static String _key(SourceBlock b) {
    final m = b.marker ?? '';
    return b.kind == BlockKind.ordered || (m.isNotEmpty && _isDigit(m.codeUnitAt(0)))
        ? 'o${m[m.length - 1]}'
        : 'b$m';
  }

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

  /// Columns of indent after the quote markers (a whole block's first line).
  static int _indentOf(SourceBlock b) {
    if (!b.kind.isWhole) return b.indent;
    final line = b.innerLines().first.of(b.source);
    var columns = 0;
    for (final c in line.codeUnits) {
      if (c == 0x20) {
        columns++;
      } else if (c == 0x09) {
        columns = (columns ~/ 4 + 1) * 4;
      } else {
        break;
      }
    }
    return columns;
  }

  /// The blocks `[from, to)` at quote level [q] as nodes, and whether a blank line separates
  /// two of them. With [head], that item line starts the first paragraph (its content).
  (List<_Node>, bool) _parse(int from, int to, int q, {int? head}) {
    final nodes = <_Node>[];
    var blankBetween = false, pendingBlank = false;
    void add(_Node n) {
      if (pendingBlank && nodes.isNotEmpty) blankBetween = true;
      pendingBlank = false;
      nodes.add(n);
    }

    var i = from;
    while (i < to) {
      final b = blocks[i];
      final isHead = i == head;
      if (!isHead && _blankAt(b, q)) {
        pendingBlank = true;
        i++;
        continue;
      }
      if (b.quoteLevel > q) {
        var j = i;
        while (j < to && blocks[j].quoteLevel > q) {
          j++;
        }
        add(_Quote(_parse(i, j, q + 1).$1));
        i = j;
        continue;
      }
      if (!isHead && refs.defines(b)) {
        i++;
        continue;
      }
      if (!isHead && _isItem(b)) {
        final (list, next) = _buildList(i, to, q);
        add(list);
        i = next;
        continue;
      }
      if (isHead || _isText(b)) {
        var j = i + 1;
        while (j < to &&
            _isText(blocks[j]) &&
            blocks[j].quoteLevel == q &&
            !_blankAt(blocks[j], q) &&
            !refs.defines(blocks[j])) {
          j++;
        }
        final lines = blocks.sublist(i, j);
        if (isHead && b.content.trim().isEmpty) lines.removeAt(0);
        if (lines.isNotEmpty) add(_Para(lines));
        i = j;
        continue;
      }
      add(_Leaf(b));
      i++;
    }
    return (nodes, blankBetween);
  }

  /// The list starting at item [i]; returns it and the index after its last item.
  (_List, int) _buildList(int i, int to, int q) {
    final first = blocks[i];
    final key = _key(first);
    final items = <_Item>[];
    var loose = false;
    var k = i;
    while (true) {
      final end = _itemEnd(k, to, q);
      final (children, blankBetween) = _parse(k, end + 1, q, head: k);
      items.add(_Item(blocks[k], children));
      loose |= blankBetween;
      var n = end + 1;
      var sawBlank = false;
      while (n < to && _blankAt(blocks[n], q)) {
        sawBlank = true;
        n++;
      }
      final next = n < to ? blocks[n] : null;
      if (next == null ||
          !_isItem(next) ||
          next.quoteLevel != q ||
          !(_key(next) == key || next.indent >= first.itemColumn)) {
        return (_List(first, items, loose: loose), end + 1);
      }
      loose |= sawBlank;
      k = n;
    }
  }

  /// Last line of the item at [k]: its children and continuation lines (`_itemEnd`).
  int _itemEnd(int k, int to, int q) {
    final item = blocks[k];
    var last = k, j = k + 1;
    var sawBlank = false;
    while (j < to) {
      final c = blocks[j];
      if (_blankAt(c, q)) {
        sawBlank = true;
        j++;
        continue;
      }
      final inside = q == 0 && c.outerIndent >= item.itemColumn; // a quote in the item
      if (c.quoteLevel != q && !inside) break;
      final continues =
          inside ||
          (_isItem(c)
              ? c.indent >= item.itemColumn
              : _indentOf(c) >= item.itemColumn || (!sawBlank && _isText(c)));
      if (!continues) break;
      last = j;
      j++;
      sawBlank = false;
    }
    return last;
  }

  // ---- Writing ----

  void _blocks(List<_Node> nodes, {required bool tight}) {
    for (final n in nodes) {
      switch (n) {
        case _Para(:final lines):
          if (!tight) _out.write('<p>');
          _lines(lines);
          _out.write(tight ? '\n' : '</p>\n');
        case _Quote(:final children):
          _out.write('<blockquote>\n');
          _blocks(children, tight: false);
          _out.write('</blockquote>\n');
        case _List():
          _list(n);
        case _Leaf(:final block):
          _leaf(block);
      }
    }
  }

  void _list(_List list) {
    final ordered =
        list.first.kind == BlockKind.ordered ||
        (list.first.marker != null && _isDigit(list.first.marker!.codeUnitAt(0)));
    if (ordered) {
      final number = int.parse(list.first.marker!.substring(0, list.first.marker!.length - 1));
      _out.write(number == 1 ? '<ol>\n' : '<ol start="$number">\n');
    } else {
      _out.write('<ul>\n');
    }
    for (final item in list.items) {
      _out.write('<li>');
      if (item.head.kind == BlockKind.task) {
        final state = item.head.taskState ?? ' ';
        if (state != ' ' && state != 'x' && state != 'X') syntax.add('task state');
        _out.write(
          state == ' '
              ? '<input disabled="" type="checkbox"> '
              : '<input checked="" disabled="" type="checkbox"> ',
        );
      }
      _blocks(item.children, tight: !list.loose);
      _out.write('</li>\n');
    }
    _out.write(ordered ? '</ol>\n' : '</ul>\n');
  }

  /// A paragraph's lines: each line's inlines, a line break where the line ends in two spaces.
  void _lines(List<SourceBlock> lines) {
    for (final (k, b) in lines.indexed) {
      final s = b.source;
      final end = _trimEnd(s, b.prefixLength, b.contentEnd);
      _inlines(s, parseInline(s, b.prefixLength, end, true, refs));
      if (k < lines.length - 1) {
        _out.write(
          b.contentEnd - end >= 2 && s.substring(end, b.contentEnd).startsWith('  ') ? '<br />\n' : '\n',
        );
      }
    }
  }

  static int _trimEnd(String s, int start, int end) {
    while (end > start && (s.codeUnitAt(end - 1) == 0x20 || s.codeUnitAt(end - 1) == 0x09)) {
      end--;
    }
    return end;
  }

  void _leaf(SourceBlock b) {
    final s = b.source;
    switch (b.kind) {
      case BlockKind.heading:
        final end = headingTextEnd(s, b.prefixLength, b.contentEnd);
        _out.write('<h${b.headingLevel}>');
        _inlines(s, parseInline(s, b.prefixLength, end, false, refs));
        _out.write('</h${b.headingLevel}>\n');
      case BlockKind.rule:
        _out.write('<hr />\n');
      case BlockKind.code when !b.isFenced || b.closed:
        final body = [for (final r in b.codeLines()) r.of(s)];
        final lang = b.language == null ? '' : ' class="language-${_esc(b.language!)}"';
        _out.write('<pre><code$lang>${_esc(body.map((l) => '$l\n').join())}</code></pre>\n');
      case BlockKind.code || BlockKind.html:
        // Drawn as its source, markers and indent included.
        _out.write('<pre><code>${_esc('${b.innerText}\n')}</code></pre>\n');
      case BlockKind.table:
        _table(b);
      case BlockKind.calloutHeader:
        syntax.add('callout');
        _out.write('<div class="callout">');
        _inlines(s, parseInline(s, b.prefixLength, _trimEnd(s, b.prefixLength, b.contentEnd), true, refs));
        _out.write('</div>\n');
      case BlockKind.footnote:
        syntax.add('footnote');
        _out.write('<div class="footnote">');
        _inlines(s, parseInline(s, b.prefixLength, _trimEnd(s, b.prefixLength, b.contentEnd), true, refs));
        _out.write('</div>\n');
      case BlockKind.frontmatter:
        syntax.add('frontmatter');
        _out.write('<pre class="properties">${_esc(b.innerText)}</pre>\n');
      case BlockKind.math:
        syntax.add(r'$$ math');
        _out.write('<div class="math">${_esc(b.innerText)}</div>\n');
      case BlockKind.comment:
        syntax.add('%% comment');
        _out.write('<pre><code>${_esc('${b.innerText}\n')}</code></pre>\n');
      default:
        // Line kinds reach here only inside an item or quote's grouping above.
        _inlines(s, parseInline(s, b.prefixLength, _trimEnd(s, b.prefixLength, b.contentEnd), true, refs));
        _out.write('\n');
    }
  }

  void _table(SourceBlock b) {
    final t = parseTable(b);
    if (t == null) {
      _out.write('<pre><code>${_esc('${b.innerText}\n')}</code></pre>\n');
      return;
    }
    final s = b.source;
    String align(int k) => switch (t.alignments[k]) {
      TableAlignment.none => '',
      TableAlignment.left => ' align="left"',
      TableAlignment.center => ' align="center"',
      TableAlignment.right => ' align="right"',
    };
    void row(PipeTableRow r, String cell) {
      _out.write('<tr>\n');
      for (var k = 0; k < t.columns; k++) {
        _out.write('<$cell${align(k)}>');
        if (k < r.cells.length) _inlines(s, parseInline(s, r.cells[k].start, r.cells[k].end, false, refs));
        _out.write('</$cell>\n');
      }
      _out.write('</tr>\n');
    }

    _out.write('<table>\n<thead>\n');
    row(t.header, 'th');
    _out.write('</thead>\n');
    if (t.rows.isNotEmpty) {
      _out.write('<tbody>\n');
      for (final r in t.rows) {
        row(r, 'td');
      }
      _out.write('</tbody>\n');
    }
    _out.write('</table>\n');
  }
}
