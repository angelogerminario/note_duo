import 'package:flutter/services.dart';

import '../document/text_buffer.dart';

/// The system's undo on the note's history (internal EDITOR §5): iOS's shake and three-finger
/// gestures and the keyboard bar's buttons reach it while the editor has the focus (⌘Z goes
/// through the editor's actions). [onChanged] runs after an undo or a redo.
class EditorUndo with UndoManagerClient {
  EditorUndo(this.document, this.onChanged);

  TextBuffer document;
  final void Function() onChanged;

  bool get _isClient => identical(UndoManager.client, this);

  void attach() {
    UndoManager.client = this;
    sync();
  }

  void detach() {
    if (_isClient) UndoManager.client = null;
  }

  /// Tells the system what can be undone now.
  void sync() {
    if (_isClient) UndoManager.setUndoState(canUndo: canUndo, canRedo: canRedo);
  }

  @override
  bool get canUndo => document.history.canUndo;

  @override
  bool get canRedo => document.history.canRedo;

  @override
  void handlePlatformUndo(UndoDirection direction) => direction == UndoDirection.undo ? undo() : redo();

  @override
  void undo() {
    if (document.undo()) onChanged();
  }

  @override
  void redo() {
    if (document.redo()) onChanged();
  }
}
