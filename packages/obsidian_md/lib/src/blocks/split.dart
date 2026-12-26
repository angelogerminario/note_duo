import '../chars.dart';
import '../inline/unescape.dart';
import 'quote.dart';
import 'source_block.dart';
import 'table.dart';

part 'split_again.dart';
part 'split_whole.dart';

/// Splits a note into editor blocks. `splitBlocks(t).map((b) => b.source).join() == t` always.
///
/// A note that is empty or ends with a line ending gets a final empty [BlockKind.blank] block
/// (source `''`): the empty last line a caret can sit on, as in any text editor.
///
/// Deliberate differences from CommonMark, for an editor that works line by line: an unclosed fence or
/// `%%` is one line, not the rest of the note; `---` under text is a divider, and `===` under text
/// stays a paragraph line (no setext headings); a table ends at the first line without a pipe; lazy
/// continuation lines are paragraphs.
List<SourceBlock> splitBlocks(String text) => _Splitter(text).split();

final _heading = RegExp(r'^(#{1,6})(?:[ \t]+|$)');
final _listMarker = RegExp(r'^([-*+]|\d{1,9}[.)])(?:[ \t]+|$)');
final _taskBox = RegExp(r'^\[(.)\](?:[ \t]+|$)', unicode: true); // `.` = one code point
final _calloutHead = RegExp(r'^\[!([^\]]+)\]');
final _footnoteDef = RegExp(r'^\[\^([^\]\s]+)\]:[ \t]*');
final _rule = RegExp(r'^([-*_])(?:[ \t]*\1){2,}[ \t]*$');

final class _Line {
  const _Line(this.start, this.contentEnd, this.end);
  final int start, contentEnd, end;
}

final class _Splitter {
  _Splitter(this.text);

  /// Goes on after [before], the blocks of [text] up to [start], the last of which starts afresh
  /// ([startsAfresh]): nothing else of what came before counts.
  _Splitter.after(this.text, List<SourceBlock> before, int start) : _read = start {
    blocks.addAll(before);
  }

  final String text;

  /// The lines read so far, from where the split starts: more are read as they are asked for ([_has]).
  final lines = <_Line>[];
  int _read = 0;
  final blocks = <SourceBlock>[];
  String? _calloutType;
  int _calloutLevel = 0;

  /// A list is open (in a quote too): a marker under a paragraph line goes on its list, it
  /// doesn't interrupt the paragraph (`_paragraphGoesOn`).
  bool _inList = false;

  /// Text columns of the open list items outside quotes, outermost first: a `>` line indented
  /// to one of them is a quote inside that item (CommonMark §5.2).
  final _itemColumns = <int>[];

  /// What was looked for in vain, by its mark and quote level: no fence of `length` or more (no `$$`)
  /// ends one before line `until`. Thousands of unclosed ones would each look down the whole note.
  final _noEnd = <(String, int), ({int length, int until})>{};

  /// Whether there is a line [i].
  bool _has(int i) {
    while (lines.length <= i) {
      if (_read >= text.length) return false;
      final nl = text.indexOf('\n', _read);
      final end = nl < 0 ? text.length : nl;
      final crlf = nl > _read && text.codeUnitAt(nl - 1) == cr;
      final next = nl < 0 ? end : nl + 1;
      lines.add(_Line(_read, crlf ? nl - 1 : end, next));
      _read = next;
    }
    return true;
  }

  String lineText(int i) => text.substring(lines[i].start, lines[i].contentEnd);

  /// Line [j] without [level] quote markers; null if it has fewer.
  String? inner(int j, int level) {
    if (level == 0) return lineText(j);
    final line = lines[j];
    final after = quotePrefixEnd(text, line.start, line.contentEnd, level);
    return after < 0 ? null : text.substring(after, line.contentEnd);
  }

  List<SourceBlock> split() {
    var i = _frontmatter();
    while (_has(i)) {
      i = _wholeAt(i) ?? _line(i);
    }
    return _ended();
  }

  /// All the lines are split.
  List<SourceBlock> _ended() {
    if (text.isEmpty || text.endsWith('\n')) {
      blocks.add(const SourceBlock(kind: BlockKind.blank, source: '', contentEnd: 0));
    }
    return blocks;
  }

  /// Adds a whole block of lines `first…last`; returns the next line.
  int _whole(
    BlockKind kind,
    int first,
    int last, {
    String? language,
    bool closed = true,
    int quoteLevel = 0,
  }) {
    final start = lines[first].start;
    if (quoteLevel == 0 || quoteLevel < _calloutLevel) _calloutType = null;
    final firstText = lineText(first);
    if (quoteLevel == 0 && firstText.isNotEmpty && !isSpaceOrTab(firstText.codeUnitAt(0))) {
      _inList = false;
    }
    final lead = quoteLevel == 0 ? columnsOf(firstText.substring(0, skipSpaces(firstText, 0))) : 0;
    final outerIndent = quoteLevel == 0 ? _itemColumnAt(lead) : 0;
    if (quoteLevel == 0) _closeItems(lead);
    blocks.add(
      SourceBlock(
        kind: kind,
        source: text.substring(start, lines[last].end),
        contentEnd: lines[last].contentEnd - start,
        language: language,
        closed: closed,
        quoteLevel: quoteLevel,
        outerIndent: outerIndent,
        calloutType: _calloutType,
      ),
    );
    return last + 1;
  }

  int _frontmatter() {
    if (!_has(0) || lineText(0).trimRight() != '---') return 0;
    for (var j = 1; _has(j); j++) {
      final t = lineText(j).trimRight();
      if (t == '---' || t == '...') return _whole(BlockKind.frontmatter, 0, j);
    }
    return 0; // unclosed: the first line is a rule
  }

  /// One-line blocks: blank, paragraph, heading, list item, task, quote, callout header, rule,
  /// footnote definition.
  int _line(int i) {
    final line = lines[i];
    final block = _parseLine(lineText(i), text.substring(line.start, line.end), line.contentEnd - line.start);
    _trackList(block);
    blocks.add(block);
    return i + 1;
  }

  /// The text column of the innermost open item a line at [indent] reaches (it is inside that
  /// item), or 0.
  int _itemColumnAt(int indent) {
    for (final c in _itemColumns.reversed) {
      if (c <= indent) return c;
    }
    return 0;
  }

  /// Closes the open items whose text column a line at [indent] doesn't reach.
  void _closeItems(int indent) {
    while (_itemColumns.isNotEmpty && indent < _itemColumns.last) {
      _itemColumns.removeLast();
    }
  }

  /// Keeps [_itemColumns]: an item opens, a line indented less than an item's text closes it
  /// (a paragraph line right under it goes on lazily), a quote at the margin closes them all.
  void _trackItems(SourceBlock b) {
    if (b.kind == BlockKind.blank) return;
    if (b.outerIndent > 0) return _closeItems(b.outerIndent);
    if (b.quoteLevel > 0) return _itemColumns.clear();
    final isItem = b.kind == BlockKind.bullet || b.kind == BlockKind.ordered || b.kind == BlockKind.task;
    final lazy = b.kind == BlockKind.paragraph && blocks.isNotEmpty && blocks.last.kind != BlockKind.blank;
    if (!lazy) _closeItems(b.indent);
    if (isItem) _itemColumns.add(b.itemColumn);
  }

  /// The text column of the open item a `>` line sits in (`- a⏎  > b`: 2), or 0: its `>` at
  /// most 3 columns past it.
  int _quoteItemColumn(String t) {
    if (_itemColumns.isEmpty) return 0;
    final lead = skipSpaces(t, 0);
    if (lead >= t.length || t.codeUnitAt(lead) != gt) return 0;
    final columns = columnsOf(t.substring(0, lead));
    final c = _itemColumnAt(columns);
    return columns - c <= 3 ? c : 0;
  }

  void _trackList(SourceBlock block) {
    _trackItems(block);
    switch (block.kind) {
      case BlockKind.blank:
        break;
      case BlockKind.bullet || BlockKind.ordered || BlockKind.task:
        _inList = true;
      case BlockKind.heading || BlockKind.rule || BlockKind.footnote
          when block.indent == 0 && block.quoteLevel == 0:
        _inList = false;
      default:
        // A line at column 0 after a blank line ends the list; right under an item it is a
        // lazy continuation.
        final afterBlank = blocks.isEmpty || blocks.last.kind == BlockKind.blank;
        if (afterBlank && block.quoteLevel == 0 && block.indent == 0) _inList = false;
    }
  }

  /// Whether a list marker is the text of the paragraph above (CommonMark §5.2): right under a
  /// paragraph line, outside a list, an item needs some text and an ordered one starts at 1.
  bool _paragraphGoesOn(String marker, String afterMarker, int quoteLevel) {
    if (_inList || blocks.isEmpty) return false;
    final above = blocks.last;
    if (above.quoteLevel != quoteLevel) return false;
    if (above.kind != BlockKind.paragraph && above.kind != BlockKind.quote) return false;
    if (afterMarker.trim().isEmpty) return true;
    return !'-*+'.contains(marker) && int.parse(marker.substring(0, marker.length - 1)) != 1;
  }

  SourceBlock _parseLine(String t, String source, int contentEnd) {
    if (t.trim().isEmpty) {
      _calloutType = null;
      return SourceBlock(kind: BlockKind.blank, source: source, contentEnd: contentEnd);
    }
    final outerIndent = _quoteItemColumn(t);
    final (quoteLevel, afterQuote) = readQuoteMarkers(t, outerIndent > 0 ? skipSpaces(t, 0) : 0, t.length);
    final innerStart = quoteLevel > 0 ? afterQuote : 0;
    final i = skipSpaces(t, innerStart);
    final indent = columnsOf(t.substring(innerStart, i));
    final rest = t.substring(i);

    // Callout context: a header opens it; body lines keep at least its quote level.
    if (quoteLevel == 0 || quoteLevel < _calloutLevel) _calloutType = null;
    SourceBlock make(
      BlockKind kind,
      int prefixLength, {
      int headingLevel = 0,
      String? marker,
      String? taskState,
      String? label,
    }) => SourceBlock(
      kind: kind,
      source: source,
      contentEnd: contentEnd,
      prefixLength: prefixLength,
      quoteLevel: quoteLevel,
      outerIndent: outerIndent,
      indent: indent,
      headingLevel: headingLevel,
      marker: marker,
      taskState: taskState,
      calloutType: _calloutType,
      label: label,
    );

    if (indent <= 3 && _rule.hasMatch(rest)) return make(BlockKind.rule, contentEnd);
    if (quoteLevel > 0 && indent == 0) {
      final callout = _calloutHead.firstMatch(rest);
      if (callout != null) {
        _calloutType = callout[1]!.trim().toLowerCase();
        _calloutLevel = quoteLevel;
        return make(BlockKind.calloutHeader, i);
      }
    }
    final heading = indent <= 3 ? _heading.firstMatch(rest) : null;
    if (heading != null) {
      return make(BlockKind.heading, i + heading[0]!.length, headingLevel: heading[1]!.length);
    }
    final list = _listMarker.firstMatch(rest);
    if (list != null && !_paragraphGoesOn(list[1]!, t.substring(i + list[0]!.length), quoteLevel)) {
      final marker = list[1]!;
      final afterMarker = i + list[0]!.length;
      final task = _taskBox.firstMatch(t.substring(afterMarker));
      if (task != null) {
        return make(BlockKind.task, afterMarker + task[0]!.length, marker: marker, taskState: task[1]);
      }
      final ordered = !'-*+'.contains(marker);
      return make(ordered ? BlockKind.ordered : BlockKind.bullet, afterMarker, marker: marker);
    }
    if (quoteLevel == 0 && indent <= 3) {
      final footnote = _footnoteDef.firstMatch(rest);
      if (footnote != null) {
        return make(BlockKind.footnote, i + footnote[0]!.length, label: footnote[1]);
      }
    }
    return make(quoteLevel > 0 ? BlockKind.quote : BlockKind.paragraph, i);
  }
}
