/// The heights blocks had when last laid out, by block id, at a width: the editor's lazy list
/// estimates the blocks it hasn't built from them, so a note shown again (another tab, back)
/// puts the same block at the same scroll offset. Kept with the note's document.
final class BlockExtents {
  final _heights = <int, (double, double)>{};

  /// The height of block [id] at [width], if it was laid out at that width.
  double? of(int id, double width) {
    final known = _heights[id];
    return known != null && (known.$1 - width).abs() < 0.5 ? known.$2 : null;
  }

  void record(int id, double width, double height) => _heights[id] = (width, height);

  /// Forgets blocks that are gone once they outnumber the note's blocks.
  void prune(Iterable<int> ids, int count) {
    if (_heights.length <= 2 * count) return;
    final keep = ids.toSet();
    _heights.removeWhere((id, _) => !keep.contains(id));
  }

  int get length => _heights.length;
}
