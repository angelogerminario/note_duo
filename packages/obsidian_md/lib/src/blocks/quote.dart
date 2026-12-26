import '../chars.dart';

/// Quote markers at the start of `s[start, end)`: up to 3 columns of indent, then `>` each
/// followed by an optional space. Returns `(levels, offset after the markers)`; at most
/// [maxLevels] levels are read.
(int, int) readQuoteMarkers(String s, int start, int end, {int maxLevels = 1 << 30}) {
  final indented = skipSpaces(s, start, end);
  if (columnsOf(s.substring(start, indented)) > 3) return (0, start);
  var i = indented;
  var levels = 0;
  while (levels < maxLevels && i < end && s.codeUnitAt(i) == gt) {
    levels++;
    i++;
    if (i < end && s.codeUnitAt(i) == space) i++;
  }
  return levels == 0 ? (0, start) : (levels, i);
}

/// Offset in `s[start, end)` after exactly [levels] quote markers, or -1 if the line has
/// fewer.
int quotePrefixEnd(String s, int start, int end, int levels) {
  final (found, offset) = readQuoteMarkers(s, start, end, maxLevels: levels);
  return found == levels ? offset : -1;
}
