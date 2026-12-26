// The arrow keys through a command dialog's rows (the app's search tests have the rest of it).
import 'package:duo_ui/duo_ui.dart';
import 'package:duo_ui/src/command_grid.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CommandGroup group(int count) => (
    label: null,
    entries: [
      for (var i = 0; i < count; i++)
        CommandEntry(icon: FLucideIcons.x, title: const Text(''), onPress: () {}),
    ],
  );

  test('the arrow keys go through columns: two groups side by side, the third three across', () {
    final grid = CommandGrid([group(2), group(3), group(4)]); // 0 1 | 2 3 4, then 5 6 7 / 8
    expect(grid.next(0, 1, 0), 2);
    expect(grid.next(2, -1, 0), 0);
    expect(grid.next(0, 0, 1), 1);
    expect(grid.next(1, 0, 1), 4, reason: 'the first column has ended');
    expect(grid.next(4, 0, 1), anyOf(6, 7));
    expect(grid.next(5, 0, 1), 8);
    expect(grid.next(8, 0, 1), anyOf(0, 2), reason: 'around to the top');
    expect(grid.next(0, 0, -1), 8);
    expect(grid.next(7, 1, 0), 7, reason: 'the line’s end');
  });

  test('a list: every row in turn, around both ends; nothing in an empty one', () {
    final grid = CommandGrid.list([group(2), group(1)]);
    expect([for (var i = 0; i < 3; i++) grid.next(i, 0, 1)], [1, 2, 0]);
    expect(grid.next(0, 0, -1), 2);
    expect(CommandGrid.list([]).next(0, 0, 1), isNull);
  });
}
