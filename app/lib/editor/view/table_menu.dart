import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/app_icons.dart';

/// What the table's menus do, on the table as it is when they're picked.
abstract interface class TableCommands {
  /// The table as it is now, and the caret's cell in it (row 0 = the header).
  TableText get table;
  (int, int)? get headCell;

  /// The table made a chart, or its chart drawn again.
  void chart();

  /// Applies [edit]; then the caret goes to the end of cell [then] (row 0 = the header), if
  /// given.
  void change(List<TextEdit> Function(TableEdits t) edit, {(int, int)? then});

  /// Data row [from] moved to [to]; the caret goes with its row.
  void moveRow(int from, int to);

  /// Column [from] moved to [to]; the caret goes with its column.
  void moveColumn(int from, int to);

  /// The table's Markdown, the caret at cell ([row], [column]).
  void editSource(int row, int column);
}

MenuAction _item(String label, IconData icon, void Function() run, {bool destructive = false}) =>
    MenuAction(icon: icon, title: label, onPress: run, destructive: destructive);

/// Data row [index]'s grip menu (internal 394): rows added around it, moved, deleted.
List<FItemGroupMixin> tableRowMenu(TableEdits table, int index, TableCommands run) {
  final row = index + 1; // in the table, the header first
  final last = table.table.rows.length - 1;
  return [
    FItemGroup(
      children: [
        _item(
          'Insert Row Above',
          FLucideIcons.arrowUpToLine,
          () => run.change((t) => t.insertRow(index), then: (row, 0)),
        ),
        _item(
          'Insert Row Below',
          FLucideIcons.arrowDownToLine,
          () => run.change((t) => t.insertRow(index + 1), then: (row + 1, 0)),
        ),
      ],
    ),
    FItemGroup(
      children: [
        if (index > 0) _item('Move Row Up', FLucideIcons.arrowUp, () => run.moveRow(index, index - 1)),
        if (index < last) _item('Move Row Down', FLucideIcons.arrowDown, () => run.moveRow(index, index + 1)),
        _item(
          'Delete Row',
          AppIcons.delete,
          () => run.change((t) => t.deleteRow(index)),
          destructive: true,
        ),
      ],
    ),
  ];
}

/// Column [column]'s grip menu (internal 394): columns added around it, moved, aligned,
/// deleted.
List<FItemGroupMixin> tableColumnMenu(TableEdits table, int column, TableCommands run) {
  final last = table.table.columns - 1;
  return [
    FItemGroup(
      children: [
        _item(
          'Insert Column Left',
          FLucideIcons.arrowLeftToLine,
          () => run.change((t) => t.insertColumn(column), then: (0, column)),
        ),
        _item(
          'Insert Column Right',
          FLucideIcons.arrowRightToLine,
          () => run.change((t) => t.insertColumn(column + 1), then: (0, column + 1)),
        ),
      ],
    ),
    FItemGroup(
      children: [
        if (column > 0)
          _item('Move Column Left', FLucideIcons.arrowLeft, () => run.moveColumn(column, column - 1)),
        if (column < last)
          _item('Move Column Right', FLucideIcons.arrowRight, () => run.moveColumn(column, column + 1)),
        _align(table, column, run),
        if (last > 0)
          _item(
            'Delete Column',
            AppIcons.delete,
            () => run.change((t) => t.deleteColumn(column)),
            destructive: true,
          ),
      ],
    ),
  ];
}

List<MenuAction> _insertRows(int row, int column, TableCommands run) => [
  _item(
    'Insert Row Above',
    FLucideIcons.arrowUpToLine,
    () => run.change((t) => t.insertRow(row < 1 ? 0 : row - 1), then: (row < 1 ? 1 : row, column)),
  ),
  _item(
    'Insert Row Below',
    FLucideIcons.arrowDownToLine,
    () => run.change((t) => t.insertRow(row), then: (row + 1, column)),
  ),
];

List<MenuAction> _insertColumns(int row, int column, TableCommands run) => [
  _item(
    'Insert Column Left',
    FLucideIcons.arrowLeftToLine,
    () => run.change((t) => t.insertColumn(column), then: (row, column)),
  ),
  _item(
    'Insert Column Right',
    FLucideIcons.arrowRightToLine,
    () => run.change((t) => t.insertColumn(column + 1), then: (row, column + 1)),
  ),
];

MenuAction _deleteRow(int row, TableCommands run) => _item(
  'Delete Row',
  AppIcons.delete,
  () => run.change((t) => t.deleteRow(row - 1)),
  destructive: true,
);

MenuAction _deleteColumn(int column, TableCommands run) => _item(
  'Delete Column',
  AppIcons.delete,
  () => run.change((t) => t.deleteColumn(column)),
  destructive: true,
);

/// The table bar's Row: the caret's row (0 = the header, which stays first) and those around it.
List<FItemGroupMixin> tableRowTools(int row, int column, TableCommands run) {
  final last = run.table.table.rows.length;
  return [
    FItemGroup(children: _insertRows(row, column, run)),
    if (row > 0 && last > 1)
      FItemGroup(
        children: [
          if (row > 1) _item('Move Row Up', FLucideIcons.arrowUp, () => run.moveRow(row - 1, row - 2)),
          if (row < last) _item('Move Row Down', FLucideIcons.arrowDown, () => run.moveRow(row - 1, row)),
        ],
      ),
  ];
}

/// The table bar's Column.
List<FItemGroupMixin> tableColumnTools(TableEdits table, int row, int column, TableCommands run) {
  final last = table.table.columns - 1;
  return [
    FItemGroup(children: _insertColumns(row, column, run)),
    if (last > 0)
      FItemGroup(
        children: [
          if (column > 0)
            _item('Move Column Left', FLucideIcons.arrowLeft, () => run.moveColumn(column, column - 1)),
          if (column < last)
            _item('Move Column Right', FLucideIcons.arrowRight, () => run.moveColumn(column, column + 1)),
        ],
      ),
  ];
}

/// The table bar's Delete: the caret's row, its column, the [whole] table.
List<FItemGroupMixin> tableDeleteTools(
  TableEdits table,
  int row,
  int column,
  TableCommands run, {
  required bool whole,
}) => [
  FItemGroup(
    children: [
      if (row > 0) _deleteRow(row, run),
      if (table.table.columns > 1) _deleteColumn(column, run),
      if (whole)
        _item(
          'Delete Table',
          FLucideIcons.table2,
          () => run.change((t) => [TextEdit(SourceRange(0, t.block.source.length), '')]),
          destructive: true,
        ),
    ],
  ),
];

/// A cell's menu (a long press or a right click; internal PARITY M7): rows and columns in and out, the
/// column's alignment, the table's Markdown.
List<FItemGroupMixin> tableCellMenu(TableEdits table, int row, int column, TableCommands run) {
  return [
    FItemGroup(children: [..._insertRows(row, column, run), if (row > 0) _deleteRow(row, run)]),
    FItemGroup(
      children: [
        ..._insertColumns(row, column, run),
        if (table.table.columns > 1) _deleteColumn(column, run),
        _align(table, column, run),
      ],
    ),
    FItemGroup(
      children: [
        MenuAction(
          icon: FLucideIcons.codeXml,
          title: 'Edit as Markdown',
          onPress: () => run.editSource(row, column),
        ),
      ],
    ),
  ];
}

MenuSubmenu _align(TableEdits table, int column, TableCommands run) => MenuSubmenu(
  icon: FLucideIcons.alignLeft,
  title: 'Align Column',
  submenu: [tableAlignments(table, column, run)],
);

/// [column]'s alignments, its own checked.
FItemGroup tableAlignments(TableEdits table, int column, TableCommands run) {
  final align = table.table.alignments[column];
  MenuAction aligned(String label, IconData icon, TableAlignment a) => MenuAction(
    icon: icon,
    title: label,
    checked: a == align,
    onPress: () => run.change((t) => t.setAlignment(column, a)),
  );
  return FItemGroup(
    children: [
      aligned('Default', FLucideIcons.alignJustify, TableAlignment.none),
      aligned('Left', FLucideIcons.alignLeft, TableAlignment.left),
      aligned('Center', FLucideIcons.alignCenter, TableAlignment.center),
      aligned('Right', FLucideIcons.alignRight, TableAlignment.right),
    ],
  );
}

/// Where item [i] is once [from] moved to [to].
int moved(int i, int from, int to) {
  if (i == from) return to;
  if (from < to && i > from && i <= to) return i - 1;
  if (to < from && i >= to && i < from) return i + 1;
  return i;
}
