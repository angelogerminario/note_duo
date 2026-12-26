import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../document/text_buffer.dart';
import '../model/table_charts.dart';
import '../model/text_sel.dart';
import 'editor_actions.dart';
import 'editor_names.dart';
import 'insert_swap.dart';
import 'strip_walk.dart';
import 'table_bar.dart' show TableTool, tableToolsOf;
import 'table_view.dart' show TableViewState;
import 'toolbar_look.dart';

/// What the toolbar needs of the editor it belongs to.
abstract interface class ToolbarHost {
  TextBuffer get document;
  EditorCommands get commands;
  bool get canEdit;
  bool get hasFocus;

  /// Takes the keyboard, or gives it back.
  void focus();
  void keyboardClosed();

  bool get canAttach;
  bool get canTakePhoto;
  Future<void> pickImages();
  Future<void> takePhoto();

  /// What the `/` menu offers this note, and what puts one of them in at the caret.
  List<SlashItem> slashCatalog();
  void insertTemplate(SlashTemplate template);

  /// The grid block [id] is drawn as, on screen.
  TableViewState? tableView(int id);
}

/// A phone's buttons that open a page of the toolbar.
enum ToolbarDoor { style, heading, list, table }

/// The editor's toolbar, apart from how it is drawn: what it shows ([look], one value), which page a
/// phone's shows ([door]), the Insert panel's swap with the keyboard ([swap]), and what a press
/// does ([press]). The editor owns it and calls [sync] after anything the look is made from changed.
class EditorBar {
  EditorBar(this.host, {required VoidCallback hideKeyboard, required VoidCallback showKeyboard})
    : swap = InsertSwap(hideKeyboard: hideKeyboard, showKeyboard: showKeyboard);

  final ToolbarHost host;
  final InsertSwap swap;

  /// The strip gone over with the keys (⌥F10).
  final walk = StripWalk();

  final _look = ValueNotifier(const ToolbarLook());
  final _door = ValueNotifier<ToolbarDoor?>(null);

  ValueListenable<ToolbarLook> get look => _look;

  /// The page a phone's toolbar shows; null: the main one.
  ValueListenable<ToolbarDoor?> get door => _door;

  /// Whether the toolbar has pages (a phone's): the table's opens by itself.
  bool paged = false;

  /// The note is edited in a table: its page has opened.
  var _inTable = false;

  /// Whether the caret has a place here yet: before, nothing is lit, and a press puts it at the end.
  var _placed = false;

  String? _text;
  SourceRange? _at;
  var _formats = ActiveFormats.none;

  /// Worked out again only when the text or the selection moved, from the editor's own blocks (no
  /// split of the note).
  ActiveFormats get _formatsNow {
    final doc = host.document.doc, at = doc.selection.range;
    if (!identical(doc.text, _text) || at != _at) {
      _text = doc.text;
      _at = at;
      _formats = host.document.engine.formats(doc.text, at, blocks: [for (final b in doc.blocks) b.block]);
    }
    return _formats;
  }

  CaretCell? get _cellNow {
    final doc = host.document.doc, b = doc.blockAt(doc.selection.head);
    final table = doc.gridOf(b), cell = table?.cellAt(doc.selection.head - b.start);
    if (table == null || cell == null) return null;
    return (
      block: b.id,
      table: table,
      row: cell.row,
      column: cell.column,
      chartable: doc.canChart(b),
      charted: doc.charts.containsKey(b.id),
    );
  }

  void sync() {
    final doc = host.document.doc, history = host.document.history, can = host.canEdit;
    if (host.hasFocus || doc.selection != const TextSel.collapsed(0)) _placed = true;
    final look = ToolbarLook(
      formats: _placed && can ? _formatsNow : ActiveFormats.none,
      cell: _placed && can ? _cellNow : null,
      focused: host.hasFocus,
      selected: !doc.selection.isCollapsed,
      canUndo: can && history.canUndo,
      canRedo: can && history.canRedo,
      canAttach: host.canAttach,
      canTakePhoto: host.canTakePhoto,
    );
    _look.value = look;
    if (look.cell == null) {
      _inTable = false;
      if (_door.value == ToolbarDoor.table) _door.value = null;
    } else if (host.hasFocus && !_inTable) {
      _inTable = true;
      if (paged && !swap.open) _door.value = ToolbarDoor.table;
    }
  }

  /// Another note in the editor: its caret has no place yet.
  void noteChanged() {
    _placed = false;
    _text = null;
    closeDoor();
    sync();
  }

  void open(ToolbarDoor door) => _door.value = door;

  void closeDoor() => _door.value = null;

  /// Whether one of the toolbar's menus is open: on a desktop it has the focus then, and the toolbar
  /// stays as it is.
  bool get menuOpen => _menus > 0;
  var _menus = 0;

  /// Opens [menu] at the button [context] is, its start on the button's with [align].
  Future<void> openMenu(
    BuildContext context,
    List<FItemGroupMixin> menu, {
    MenuAlign align = MenuAlign.center,
  }) async {
    if (menu.isEmpty) return;
    _menus++;
    await showMenuOverlay(context: context, menu: menu, align: align);
    _menus--;
    if (!_disposed && !menuOpen && !host.hasFocus) left();
  }

  /// The note is not being edited any more: nothing stays open.
  void left() {
    _inTable = false;
    walk.end();
    closeDoor();
    swap.drop();
    sync();
  }

  /// The caret's table's buttons; none out of a table.
  List<TableTool> get tableTools => switch (_look.value.cell) {
    null => const [],
    final cell => tableToolsOf(
      cell.table,
      (cell.row, cell.column),
      () => host.tableView(cell.block),
      chartable: cell.chartable,
      charted: cell.charted,
    ),
  };

  /// Does what [name] says at the caret (it does nothing where its button is grey).
  void press(EditorName name) {
    if (!_look.value.can(name)) return;
    if (name == EditorName.undo || name == EditorName.redo) {
      if (!host.hasFocus) host.focus();
      name == EditorName.undo ? host.commands.undo() : host.commands.redo();
      return sync();
    }
    _ready();
    switch (name) {
      case EditorName.photo:
        unawaited(host.pickImages());
      case EditorName.camera:
        unawaited(host.takePhoto());
      case EditorName.tag:
        _type('#');
      case _:
        if (name.command case final command?) {
          host.commands.runCommand(command);
        } else if (offered(name).firstOrNull case final item?) {
          host.insertTemplate(item.template);
        }
    }
    sync();
  }

  /// Puts one of [offered]'s in: a callout's kind, a day.
  void insert(SlashItem item) {
    if (!_look.value.takesBlocks) return;
    _ready();
    host.insertTemplate(item.template);
    sync();
  }

  /// What `/` has for [name] in this note: the callouts' kinds, the dates' days, else one or none.
  List<SlashItem> offered(EditorName name) => [
    for (final item in host.slashCatalog())
      if (EditorName.of(item.template) == name) item,
  ];

  void hideKeyboard() => host.keyboardClosed();

  /// The note takes the keyboard again; the caret goes to its end when it had no place.
  void _ready() {
    if (!_placed) {
      _placed = true;
      host.commands.select(TextSel.collapsed(host.document.doc.text.length));
    }
    if (!host.hasFocus) host.focus();
  }

  /// Types [trigger] at the caret, after a space when it would join a word.
  void _type(String trigger) {
    final doc = host.document.doc, at = doc.selection.start;
    final joins = at > 0 && !' \t\r\n'.contains(doc.text[at - 1]);
    host.commands.replaceSelection(joins ? ' $trigger' : trigger);
  }

  var _disposed = false;

  void dispose() {
    _disposed = true;
    swap.dispose();
    walk.dispose();
    _look.dispose();
    _door.dispose();
  }
}
