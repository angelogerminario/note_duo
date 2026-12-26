import 'package:flutter/foundation.dart' show immutable;
import 'package:obsidian_md/obsidian_md.dart';

import 'editor_names.dart';

/// The caret's place in a grid table: the block, the table as it was read, the cell, and whether it
/// can be, or is, a chart.
typedef CaretCell = ({int block, TableText table, int row, int column, bool chartable, bool charted});

/// All that the toolbar shows, one value: while it is the same, the bar builds nothing.
@immutable
class ToolbarLook {
  const ToolbarLook({
    this.formats = ActiveFormats.none,
    this.cell,
    this.focused = false,
    this.selected = false,
    this.canUndo = false,
    this.canRedo = false,
    this.canAttach = false,
    this.canTakePhoto = false,
  });

  /// What the selection already is.
  final ActiveFormats formats;

  /// The table's cell the caret is in; null out of one.
  final CaretCell? cell;

  /// The note is being edited; some of its text is selected.
  final bool focused, selected;
  final bool canUndo, canRedo;

  /// Whether pictures can go in, and whether there is a camera.
  final bool canAttach, canTakePhoto;

  /// Whether a line can be made something else, or a block put in, at the caret: not in a table's cell,
  /// not in code.
  bool get takesBlocks => cell == null && !formats.verbatim;

  /// Whether [name] does something at the caret; its button is grey when not.
  bool can(EditorName name) => switch (name) {
    EditorName.undo => canUndo,
    EditorName.redo => canRedo,
    _ when formats.verbatim => false,
    EditorName.photo => canAttach,
    EditorName.camera => canTakePhoto,
    EditorName.outdent || EditorName.indent => takesBlocks,
    EditorName.link || EditorName.tag => true,
    _ => name.style != null || takesBlocks,
  };

  /// Whether the selection already is [name]: its button is lit, and takes it away.
  bool lit(EditorName name) => switch (name) {
    _ when !can(name) => false,
    EditorName.quote => formats.quoted,
    EditorName.link => formats.link,
    _ => switch ((name.style, name.block)) {
      (final style?, _) => formats.has(style),
      (_, final block?) => formats.block == block,
      _ => false,
    },
  };

  /// The heading the selection is; null in plain text.
  EditorName? get heading => EditorName.headings.skip(1).where(lit).firstOrNull;

  /// The list (or the quote) the selection is in.
  EditorName? get list => EditorName.lists.where(lit).firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is ToolbarLook &&
      other.formats == formats &&
      other.cell == cell &&
      other.focused == focused &&
      other.selected == selected &&
      other.canUndo == canUndo &&
      other.canRedo == canRedo &&
      other.canAttach == canAttach &&
      other.canTakePhoto == canTakePhoto;

  @override
  int get hashCode =>
      Object.hash(formats, cell, focused, selected, canUndo, canRedo, canAttach, canTakePhoto);
}
