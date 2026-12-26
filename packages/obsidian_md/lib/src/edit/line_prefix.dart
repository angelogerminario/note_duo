import '../chars.dart';

/// A list marker as written: `-`, `*`, `+` or a number with `.` / `)`.
final class ListMarker {
  const ListMarker.bullet(this.char) : number = null;
  const ListMarker.ordered(int this.number, this.char);

  /// The bullet, or the delimiter after the number.
  final String char;
  final int? number;

  bool get isOrdered => number != null;

  /// Marker text with a trailing space; ordered markers take [n] instead of their number.
  String text([int? n]) => isOrdered ? '${n ?? number}$char ' : '$char ';

  @override
  bool operator ==(Object other) => other is ListMarker && other.char == char && other.number == number;

  @override
  int get hashCode => Object.hash(char, number);

  @override
  String toString() => isOrdered ? 'ordered($number$char)' : 'bullet($char)';
}

/// The leading Markdown syntax of one line, read from the raw text (so it works mid-typing,
/// on `- ` with nothing after it):
///
/// `indent` `quote` `listIndent` `marker` `task` | content   (lists, maybe in quotes)
/// `indent` `quote` `heading` | content                      (headings)
final class LinePrefix {
  LinePrefix._();

  /// Whitespace before the first `>` (or before the marker when there's no quote).
  String indent = '';

  /// `>` levels with their spaces: `> ` or `> > `.
  String quote = '';

  /// Whitespace between the quote and the list marker.
  String listIndent = '';
  ListMarker? marker;

  /// The marker with its trailing space (`- `, `12. `; `-` at the end of a line).
  String markerText = '';

  /// The character between the task brackets.
  String? task;

  /// `[ ] ` (maybe without the trailing space at the end of a line).
  String taskText = '';

  /// Heading level (only without a list marker).
  int heading = 0;

  /// `## `.
  String headingText = '';

  int get quoteLevels => '>'.allMatches(quote).length;
  bool get isListItem => marker != null;
  bool get isOrdered => marker?.isOrdered ?? false;

  /// Everything before the content.
  String get text => '$indent$quote$listIndent$markerText$taskText$headingText';
  int get length => text.length;

  /// Indent that decides list nesting.
  int get nestingWidth => _width(quote.isEmpty ? indent : listIndent);

  /// Offset in the line where list indentation is inserted or removed.
  int get nestingInsertOffset => quote.isEmpty ? 0 : indent.length + quote.length;

  /// Indent, quote and list indent: what the next line of the same item starts with.
  String get nest => '$indent$quote$listIndent';

  String content(String line) => line.length <= length ? '' : line.substring(length);

  /// Marker for the next sibling (`- ` → `- `, `3. ` → `4. `).
  String get nextMarkerText {
    final m = marker;
    if (m == null) return '';
    return m.isOrdered ? m.text(m.number! + 1) : m.text();
  }

  static LinePrefix parse(String line) {
    final p = LinePrefix._();
    final n = line.length;
    var i = 0;
    String take(bool Function(int c) pred) {
      final start = i;
      while (i < n && pred(line.codeUnitAt(i))) {
        i++;
      }
      return line.substring(start, i);
    }

    bool ws(int c) => c == space || c == tab;
    bool wsAt(int k) => k == n || ws(line.codeUnitAt(k));

    p.indent = take(ws);
    // Quotes: `>` and an optional space, repeated (`> > `, `>>`).
    final quote = StringBuffer();
    while (i < n && line.codeUnitAt(i) == gt) {
      quote.write('>');
      i++;
      if (i < n && line.codeUnitAt(i) == space) {
        quote.write(' ');
        i++;
      }
      final save = i;
      final spaces = take((c) => c == space);
      if (i < n && line.codeUnitAt(i) == gt) {
        quote.write(spaces);
      } else {
        i = save;
      }
    }
    p.quote = quote.toString();
    final more = take(ws);
    if (p.quote.isEmpty) {
      p.indent += more;
    } else {
      p.listIndent = more;
    }

    final markerStart = i;
    if (i < n && '-*+'.contains(line[i]) && wsAt(i + 1)) {
      p.marker = ListMarker.bullet(line[i]);
      i++;
    } else {
      final digits = take(isDigit);
      if (digits.isNotEmpty &&
          digits.length <= 9 &&
          i < n &&
          (line[i] == '.' || line[i] == ')') &&
          wsAt(i + 1)) {
        p.marker = ListMarker.ordered(int.parse(digits), line[i]);
        i++;
      } else {
        i = markerStart;
      }
    }

    if (p.marker != null) {
      if (i < n && ws(line.codeUnitAt(i))) i++;
      p.markerText = line.substring(markerStart, i);
      // A task box `[c]` followed by a space or the end of the line; `c` may be an emoji.
      if (i < n && line.codeUnitAt(i) == lbracket && i + 1 < n) {
        final width = isLeadSurrogate(line.codeUnitAt(i + 1)) && i + 2 < n ? 2 : 1;
        final close = i + 1 + width;
        if (close < n && line.codeUnitAt(close) == rbracket && wsAt(close + 1)) {
          p.task = line.substring(i + 1, close);
          p.taskText = line.substring(i, close + 1 < n ? close + 2 : close + 1);
        }
      }
    } else {
      final hashes = take((c) => c == hash);
      if (hashes.isNotEmpty && hashes.length <= 6 && wsAt(i)) {
        if (i < n) i++;
        p.heading = hashes.length;
        p.headingText = line.substring(markerStart, i);
      } else {
        i = markerStart;
      }
    }
    return p;
  }
}

/// Visual indent width (tab = 4).
int _width(String s) {
  var w = 0;
  for (final c in s.codeUnits) {
    w += c == tab ? 4 : (c == space ? 1 : 0);
  }
  return w;
}

bool _blank(String line) => line.trim().isEmpty;

/// Renumbers ordered items in [lines] in place, per nesting level, keeping the first number
/// of each list. Blank lines don't break a list; other lines at nesting width 0 do.
void renumberOrderedLists(List<String> lines) {
  final stack = <({int width, int quote, bool ordered, int number})>[];
  for (var i = 0; i < lines.length; i++) {
    if (_blank(lines[i])) continue;
    final p = LinePrefix.parse(lines[i]);
    final marker = p.marker;
    if (marker == null) {
      if (p.nestingWidth == 0) stack.clear();
      continue;
    }
    final w = p.nestingWidth, q = p.quoteLevels;
    while (stack.isNotEmpty && (stack.last.quote != q || stack.last.width > w)) {
      stack.removeLast();
    }
    final top = stack.isEmpty ? null : stack.last;
    if (marker.isOrdered) {
      if (top != null && top.width == w && top.ordered) {
        final next = top.number + 1;
        stack[stack.length - 1] = (width: w, quote: q, ordered: true, number: next);
        if (next != marker.number) {
          final at = p.nest.length;
          final digits = marker.number.toString().length;
          lines[i] = lines[i].replaceRange(at, at + digits, '$next');
        }
      } else {
        if (top != null && top.width == w) stack.removeLast();
        stack.add((width: w, quote: q, ordered: true, number: marker.number!));
      }
    } else {
      if (top != null && top.width == w) stack.removeLast();
      stack.add((width: w, quote: q, ordered: false, number: 0));
    }
  }
}

/// Whether a line is only spaces and tabs.
bool isBlankLine(String line) => _blank(line);
