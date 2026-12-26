/// A half-open range `[start, end)` of a note's text in **UTF-16 code units** (Dart `String`
/// indices).
final class SourceRange {
  const SourceRange(this.start, this.end) : assert(start <= end);

  /// An empty range at [offset].
  const SourceRange.at(int offset) : this(offset, offset);

  final int start;
  final int end;

  int get length => end - start;
  bool get isEmpty => end == start;

  /// Whether [offset] is inside (the end excluded).
  bool contains(int offset) => offset >= start && offset < end;

  /// Whether a caret at [offset] touches the range (the end included).
  bool touches(int offset) => offset >= start && offset <= end;

  bool intersects(SourceRange other) => start < other.end && other.start < end;

  bool covers(SourceRange other) => start <= other.start && other.end <= end;

  SourceRange shift(int delta) => SourceRange(start + delta, end + delta);

  String of(String text) => text.substring(start, end);

  @override
  bool operator ==(Object other) => other is SourceRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '[$start..$end)';
}
