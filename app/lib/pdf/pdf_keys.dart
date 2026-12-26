import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pdf_document.dart';
import 'pdf_gestures.dart';
import 'pdf_tools.dart';

/// A PDF view's keys: [reading]'s, undo and redo, deleting what the lasso selected, Esc. A field of its
/// own with the keyboard (the pen's hex color) has them all but Esc.
Map<ShortcutActivator, VoidCallback> pdfKeys(
  PdfDocument document,
  PdfTools tools,
  Map<ShortcutActivator, VoidCallback> reading,
) => {
  if (!tools.typing) ...{
    ...reading,
    const SingleActivator(LogicalKeyboardKey.keyY, control: true): document.redo,
    for (final meta in [true, false]) ...{
      SingleActivator(LogicalKeyboardKey.keyZ, meta: meta, control: !meta): document.undo,
      SingleActivator(LogicalKeyboardKey.keyZ, meta: meta, control: !meta, shift: true): document.redo,
    },
    for (final key in [LogicalKeyboardKey.backspace, LogicalKeyboardKey.delete])
      SingleActivator(key): () {
        if (tools.hasSelection) deleteSelection(document, tools);
      },
  },
  const SingleActivator(LogicalKeyboardKey.escape): () {
    if (tools.styling == null && !tools.hasSelection) return tools.read();
    tools.styling = null;
    tools.clearSelection();
  },
};
