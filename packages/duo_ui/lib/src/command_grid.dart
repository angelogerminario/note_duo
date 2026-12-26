import 'command_dialog.dart';

/// Where a command dialog's rows are, for the arrow keys: one under another ([CommandGrid.list]),
/// or in columns: with three groups or more the first two side by side, the others in [columns]
/// read across.
class CommandGrid {
  CommandGrid(List<CommandGroup> groups) : pairs = groups.length > 2 {
    var start = 0;
    final starts = [for (final g in groups) (start, start += g.entries.length)];
    if (pairs) {
      final (a, b) = (starts[0], starts[1]);
      final deepest = a.$2 - a.$1 > b.$2 - b.$1 ? a.$2 - a.$1 : b.$2 - b.$1;
      for (var i = 0; i < deepest; i++) {
        _lines.add([if (a.$1 + i < a.$2) (a.$1 + i, 0.25), if (b.$1 + i < b.$2) (b.$1 + i, 0.75)]);
      }
    }
    for (final (from, to) in starts.skip(pairs ? 2 : 0)) {
      for (var i = from; i < to; i += columns) {
        _lines.add([for (var c = 0; c < columns && i + c < to; c++) (i + c, (c + 0.5) / columns)]);
      }
    }
  }

  CommandGrid.list(List<CommandGroup> groups) : pairs = false {
    final count = groups.fold(0, (sum, g) => sum + g.entries.length);
    for (var i = 0; i < count; i++) {
      _lines.add([(i, 0.5)]);
    }
  }

  static const columns = 3;

  /// Whether the first two groups are side by side.
  final bool pairs;

  /// Each line's rows: the row's place among all, how far across it is (0 to 1).
  final _lines = <List<(int, double)>>[];

  /// The row [dx] across or [dy] lines down from [from]; past the last line the first one, past a
  /// line's end the row itself. Null when there are no rows.
  int? next(int from, int dx, int dy) {
    if (_lines.isEmpty) return null;
    final line = _lines.indexWhere((l) => l.any((r) => r.$1 == from));
    if (line < 0) return _lines.first.first.$1;
    final at = _lines[line].indexWhere((r) => r.$1 == from);
    if (dy == 0) return _lines[line][(at + dx).clamp(0, _lines[line].length - 1)].$1;
    final x = _lines[line][at].$2;
    return _lines[(line + dy) % _lines.length]
        .reduce((a, b) => (b.$2 - x).abs() < (a.$2 - x).abs() ? b : a)
        .$1;
  }
}
