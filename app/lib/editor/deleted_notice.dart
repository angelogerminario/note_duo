import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show Key, VoidCallback;
import 'package:obsidian_md/obsidian_md.dart' show TextEdit;

import '../design/design.dart';
import 'document/note_document.dart';
import 'model/keyboard_rules.dart' show DocEdit;
import 'model/text_sel.dart';

/// Says [message], with Undo, after an edit of [document] took something out of it. Nothing changed
/// since: that edit undone. Else [putBack], the edit of the text as it is then that adds it again
/// (none: it can't be). The page may be closed by then: the file is written. What it returns takes
/// the notice away early.
VoidCallback offerPutBack(
  Notices notices,
  NoteDocument document, {
  required String message,
  required Key key,
  required TextEdit? Function(String text) putBack,
  VoidCallback? onUndo,
}) {
  final after = document.doc.text;
  return notices.undo(
    message,
    key: key,
    icon: AppIcons.delete,
    onUndo: () {
      onUndo?.call();
      if (document.doc.text == after && document.undo()) return;
      unawaited(_putBack(document, putBack));
    },
  );
}

Future<void> _putBack(NoteDocument document, TextEdit? Function(String text) putBack) async {
  if (document.canEdit) {
    final edit = putBack(document.doc.text);
    if (edit == null) return;
    final end = edit.range.start + edit.replacement.length;
    document.apply(DocEdit(edit.range.start, edit.range.end, edit.replacement, TextSel.collapsed(end)));
    return;
  }
  if (document.readOnly) return;
  try {
    final text = await document.vault.readText(document.path);
    final edit = putBack(text);
    if (edit == null) return;
    await document.vault.writeText(
      document.path,
      text.replaceRange(edit.range.start, edit.range.end, edit.replacement),
    );
  } on Object {
    return; // the note was deleted meanwhile
  }
}
