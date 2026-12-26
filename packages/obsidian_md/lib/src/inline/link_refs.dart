import '../blocks/source_block.dart';
import '../chars.dart';
import '../source_range.dart';
import 'unescape.dart';

/// A link reference definition (CommonMark §4.7): `[label]: destination "title"`, on one line
/// or more (the destination and the title may each start on the next line).
final class LinkDefinition {
  const LinkDefinition(this.url, this.title, this.destination);

  /// The destination as written (escapes kept, as an inline link's `InlineNode.url`).
  final String url;

  /// The title, its backslash escapes resolved.
  final String? title;

  /// Where [url] is: in the text `linkDefinitionIn` read; from [LinkRefs], in the source of the
  /// block (the line) holding it.
  final SourceRange destination;
}

/// The link reference definitions of a note (CommonMark §4.7): which of its blocks are
/// definitions' lines, and the definition of each label, the first one of a label winning. A
/// definition starts on a paragraph or quote line that isn't a paragraph's continuation (a
/// line after definitions only is not one) and may go on over the paragraph's next lines.
final class LinkRefs {
  LinkRefs._(this._byLabel, this._lines);

  /// A note without definitions.
  static final none = LinkRefs._(const {}, const {});

  /// The most lines one definition is looked for in (a title over more is text).
  static const maxLines = 20;

  factory LinkRefs.of(Iterable<SourceBlock> blocks) {
    final list = blocks is List<SourceBlock> ? blocks : blocks.toList();
    final byLabel = <String, LinkDefinition>{};
    final lines = Map<SourceBlock, ({SourceRange range, String url})?>.identity();
    var previousDefines = false;
    for (var i = 0; i < list.length;) {
      final b = list[i];
      final found = _canDefine(b) && (previousDefines || !_continues(i > 0 ? list[i - 1] : null, b))
          ? _definitionAt(list, i)
          : null;
      if (found == null) {
        previousDefines = false;
        i++;
        continue;
      }
      byLabel.putIfAbsent(found.label, () => found.definition);
      for (var k = 0; k < found.lines; k++) {
        lines[list[i + k]] = k == found.destinationLine ? found.destination : null;
      }
      previousDefines = true;
      i += found.lines;
    }
    return byLabel.isEmpty ? none : LinkRefs._(byLabel, lines);
  }

  final Map<String, LinkDefinition> _byLabel;
  final Map<SourceBlock, ({SourceRange range, String url})?> _lines;

  bool get isEmpty => _byLabel.isEmpty;

  /// The definition of [label] (as written: case and spacing don't matter).
  LinkDefinition? operator [](String label) => _byLabel[normalizeLinkLabel(label)];

  /// Whether [block] (one of the note's, by identity) is a line of a definition.
  bool defines(SourceBlock block) => _lines.containsKey(block);

  /// The destination on [block], a definition's line: where it is in the block's source and
  /// the URL as written. Null for a definition's other lines (its label, its title) and
  /// other blocks.
  ({SourceRange range, String url})? destinationOn(SourceBlock block) => _lines[block];

  /// Whether [block] reads the same with these definitions as [same], its equal in another version of
  /// the note, does with [others]: as a line of a definition itself, and in what its labels lead to.
  bool readsAs(SourceBlock block, LinkRefs others, SourceBlock same) =>
      identical(this, others) && identical(block, same) ||
      defines(block) == others.defines(same) &&
          destinationOn(block) == others.destinationOn(same) &&
          (!block.source.contains('[') || sameLabels(others));

  /// Whether the same labels lead to the same places.
  bool sameLabels(LinkRefs others) {
    if (identical(_byLabel, others._byLabel)) return true;
    if (_byLabel.length != others._byLabel.length) return false;
    for (final MapEntry(:key, :value) in _byLabel.entries) {
      final other = others._byLabel[key];
      if (other == null || other.url != value.url || other.title != value.title) return false;
    }
    return true;
  }

  static bool _canDefine(SourceBlock b) => b.kind == BlockKind.paragraph || b.kind == BlockKind.quote;

  /// Whether [b] goes on with the paragraph [previous] ends: a definition can't interrupt one.
  static bool _continues(SourceBlock? previous, SourceBlock b) {
    if (previous == null || previous.kind != b.kind) return false;
    return b.kind == BlockKind.paragraph ||
        (previous.quoteLevel == b.quoteLevel && previous.content.trim().isNotEmpty);
  }

  /// The definition starting on `list[i]`: its label, how many lines it takes and which of
  /// them holds the destination (and where, in that block's source).
  static ({
    String label,
    LinkDefinition definition,
    int lines,
    int destinationLine,
    ({SourceRange range, String url}) destination,
  })?
  _definitionAt(List<SourceBlock> list, int i) {
    final b = list[i];
    if (!_opensLabel(b)) return null;
    // One line first: a definition with its title on this line can't go on.
    final one = linkDefinitionIn(b.source, b.prefixLength, b.contentEnd);
    final more = i + 1 < list.length && _continues(b, list[i + 1]);
    if (one != null && (one.definition.title != null || !more)) {
      final d = one.definition;
      return (
        label: one.label,
        definition: d,
        lines: 1,
        destinationLine: 0,
        destination: (range: d.destination, url: d.url),
      );
    }
    if (!more) return null;
    // The paragraph's next lines, joined by `\n`; [starts]: where each begins in the text.
    final text = StringBuffer(b.source.substring(b.prefixLength, b.contentEnd));
    final starts = [0];
    for (var j = i + 1; j < list.length && j - i < maxLines && _continues(list[j - 1], list[j]); j++) {
      final l = list[j];
      text.write('\n');
      starts.add(text.length);
      text.write(l.source.substring(l.prefixLength, l.contentEnd));
    }
    final s = text.toString();
    final found = linkDefinitionIn(s, 0, s.length);
    if (found == null) return null;
    final d = found.definition;
    var lines = 1, at = 0;
    while (lines < starts.length && starts[lines] <= found.next) {
      lines++;
    }
    while (at + 1 < starts.length && starts[at + 1] <= d.destination.start) {
      at++;
    }
    final line = list[i + at];
    final shift = line.prefixLength - starts[at];
    return (
      label: found.label,
      definition: LinkDefinition(d.url, d.title, d.destination.shift(shift)),
      lines: lines,
      destinationLine: at,
      destination: (range: d.destination.shift(shift), url: d.url),
    );
  }

  /// Whether [b]'s content starts with `[` after up to 3 spaces.
  static bool _opensLabel(SourceBlock b) {
    final i = skipSpaces(b.source, b.prefixLength, b.contentEnd);
    return i - b.prefixLength <= 3 && i < b.contentEnd && b.source.codeUnitAt(i) == lbracket;
  }
}

/// A link label as definitions are matched (CommonMark §4.7): trimmed, its whitespace runs one
/// space, case-folded (as commonmark.js does: lower, then upper case; Dart's upper case keeps
/// `ß`, so it becomes `ss` first: `ẞ` matches `SS`).
String normalizeLinkLabel(String label) =>
    label.trim().replaceAll(RegExp(r'[ \t\r\n]+'), ' ').toLowerCase().replaceAll('ß', 'ss').toUpperCase();

/// End of a link label starting after its `[` at [from]: the index of its `]`, or -1 when
/// there is none before [end], an unescaped `[` comes first, it is longer than 999 characters
/// or has only whitespace (CommonMark §6.3).
int linkLabelEnd(String s, int from, int end) {
  var blank = true;
  for (var i = from; i < end && i - from <= 999; i++) {
    final c = s.codeUnitAt(i);
    if (c == lbracket) return -1;
    if (c == rbracket) return blank ? -1 : i;
    if (!isWhitespace(c)) blank = false;
    if (c == backslash && i + 1 < end) {
      i++;
      blank = false;
    }
  }
  return -1;
}

/// The definition `s[start, end)` begins with, its label normalized, and `next`: where it ends
/// ([end], or the `\n` ending its last line); null when it doesn't begin with one. The text may
/// be lines joined by `\n` (a paragraph's): the label, the destination and the title may each
/// go on to the next line, as CommonMark §4.7 allows.
({String label, LinkDefinition definition, int next})? linkDefinitionIn(String s, int start, int end) {
  var i = start;
  while (i < end && i - start < 3 && s.codeUnitAt(i) == space) {
    i++;
  }
  if (i >= end || s.codeUnitAt(i) != lbracket) return null;
  final labelEnd = linkLabelEnd(s, i + 1, end);
  if (labelEnd < 0 || labelEnd + 1 >= end || s.codeUnitAt(labelEnd + 1) != colon) return null;
  final label = s.substring(i + 1, labelEnd);
  i = _spacesAndALineEnd(s, labelEnd + 2, end);
  int ds, de, after;
  if (i < end && s.codeUnitAt(i) == lt) {
    ds = i + 1;
    var j = ds;
    while (j < end && s.codeUnitAt(j) != gt && s.codeUnitAt(j) != lt && s.codeUnitAt(j) != lf) {
      j += s.codeUnitAt(j) == backslash && j + 1 < end ? 2 : 1;
    }
    if (j >= end || s.codeUnitAt(j) != gt) return null;
    de = j;
    after = j + 1;
  } else {
    ds = i;
    var j = i, parens = 0;
    while (j < end) {
      final c = s.codeUnitAt(j);
      if (c == backslash && j + 1 < end) {
        j += 2;
        continue;
      }
      if (c <= space || c == 0x7F) break;
      if (c == lparen) parens++;
      if (c == rparen && --parens < 0) return null;
      j++;
    }
    if (j == ds || parens != 0) return null;
    de = after = j;
  }
  // A title must follow spaces or a line end, and only spaces may follow it on its last line;
  // otherwise the definition ends with the destination's line, if nothing else is on it.
  String? title;
  var next = -1;
  final t = _spacesAndALineEnd(s, after, end);
  if (t > after && t < end) {
    final open = s.codeUnitAt(t);
    if (open == dquote || open == squote || open == lparen) {
      final close = open == lparen ? rparen : open;
      var k = t + 1;
      while (k < end && s.codeUnitAt(k) != close && !(open == lparen && s.codeUnitAt(k) == lparen)) {
        k += s.codeUnitAt(k) == backslash && k + 1 < end ? 2 : 1;
      }
      final e = k < end && s.codeUnitAt(k) == close ? skipSpaces(s, k + 1, end) : -1;
      if (e == end || (e >= 0 && s.codeUnitAt(e) == lf)) {
        title = unescapeMarkdown(s.substring(t + 1, k));
        next = e;
      }
    }
  }
  if (next < 0) {
    next = skipSpaces(s, after, end);
    if (next < end && s.codeUnitAt(next) != lf) return null;
  }
  return (
    label: normalizeLinkLabel(label),
    definition: LinkDefinition(s.substring(ds, de), title, SourceRange(ds, de)),
    next: next,
  );
}

/// Past spaces and tabs, at most one line end, and the spaces and tabs after it.
int _spacesAndALineEnd(String s, int i, int end) {
  i = skipSpaces(s, i, end);
  return i < end && s.codeUnitAt(i) == lf ? skipSpaces(s, i + 1, end) : i;
}
