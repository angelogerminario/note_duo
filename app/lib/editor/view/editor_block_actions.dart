import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../document/text_buffer.dart';
import '../model/keyboard_rules.dart';
import 'block_menu.dart';
import 'editor_actions.dart';
import 'editor_bar.dart';
import 'element_menu.dart';
import 'note_editor.dart';
import 'selection_chrome.dart';
import 'table_view.dart';
import 'task_box.dart';
import 'toolbar_menus.dart' show wordsMenu;

/// A task's box and the block actions' menu (internal PARITY B3), for the editor's hosts.
mixin EditorBlockActions on State<NoteEditor> {
  TextBuffer get document;
  bool get canEdit;
  SelectionChrome get chrome;
  void focus();
  EditorCommands get commands;
  EditorBar get bar;
  List<SlashItem> slashCatalog();
  TableViewState? tableView(int id);

  void setTaskState(int id, String state) {
    final doc = document.doc;
    final i = doc.indexOf(id);
    if (i >= 0) document.run(SetTaskStatus(state), at: doc.blocks[i].contentStart);
  }

  void toggleTask(int id) {
    final block = document.doc.blocks[document.doc.indexOf(id)].block;
    setTaskState(id, toggledTaskState(block.taskState ?? ' '));
  }

  /// The menu of the callout, code, formula or embed in block [id] (its ⋯): it changes that element
  /// alone; the caret and the keyboard stay as they are.
  void showElementMenu(int id, Rect at) {
    final i = document.doc.indexOf(id);
    if (!canEdit || i < 0) return;
    chrome.hideMenu();
    showContextMenuBy(
      context,
      at,
      elementMenu(document.doc.blocks[i], slashCatalog(), context.tokens.named, (command) {
        final doc = document.doc, i = doc.indexOf(id);
        if (i < 0) return;
        final at = SourceRange.at(doc.blocks[i].contentStart);
        final result = document.engine.apply(command, doc.text, at);
        final edit = result == null ? null : sliceEdit(doc, result.edits);
        if (edit != null) document.apply(edit);
      }),
    );
  }

  /// The block actions for the caret's block, as a context menu by [at] (global: a right
  /// click's point as an empty rect, or the caret's line, which it then doesn't cover); in a
  /// grid table, its cell's menu (rows, columns, alignment, its Markdown). With [words] (a right
  /// click), what can be done to the selected ones comes first.
  void showBlockActions(Rect at, {bool words = false}) {
    if (!canEdit) return;
    chrome.hideMenu();
    final first = words && !document.doc.selection.isCollapsed ? wordsMenu(bar) : const <FItemGroupMixin>[];
    if (commands.caretTable case final i?) {
      final b = document.doc.blocks[i];
      return tableView(b.id)?.showCellMenu(at, document.doc.selection.head - b.start, first: first);
    }
    showContextMenuBy(context, at, [
      ...first,
      ...blockMenu((command) {
        focus();
        if (commands.runCommand(command, ofBlock: true) && !document.doc.selection.isCollapsed) {
          chrome.showMenuAfterLayout();
        }
      }),
    ]);
  }
}
