import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart' show VaultItemKind;

import '../../design/design.dart' show showMessage;
import '../../platform/external_drop.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/primary_selection.dart';
import '../../workspace/library_drag.dart';
import '../document/text_buffer.dart';
import '../model/editor_doc.dart';
import '../model/keyboard_rules.dart';
import '../model/table_input.dart' show tableGuard;
import '../model/text_sel.dart';
import 'canvas_picker.dart';
import 'editor_actions.dart';
import 'note_editor.dart';

/// Paste and drop as embeds (internal PARITY M40): text pastes as text; images and files on the pasteboard
/// are saved as attachments and embedded at the caret, a file dragged from the sidebar or another
/// app where it's dropped, each on its own line; text dropped from another app goes in at the drop
/// point.
mixin EditorAttachments on State<NoteEditor> {
  TextBuffer get document;
  EditorDoc get doc;
  EditorCommands get commands;
  bool get canEdit;
  int? offsetAtGlobal(Offset global);
  void edited();
  void focus();

  bool get _canAttach => canEdit && widget.links != null;

  /// Whether a paste would bring images or files (the iOS menu offers its own Paste then: the
  /// system's shows only for text).
  Future<bool> canPasteFiles() async => _canAttach && await widget.links!.canPasteFiles();

  Future<void> paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && text.isNotEmpty) return commands.replaceSelection(doc.withLineEndings(text));
    if (!_canAttach) return;
    final targets = await widget.links!.pasteFiles();
    if (!mounted || targets.isEmpty) return;
    if (!doc.selection.isCollapsed) commands.replaceSelection(''); // a selection is replaced, as by text
    insertEmbeds(targets, doc.selection.start);
  }

  /// Whether images and canvases can go in (the slash menu's Image and canvases, the toolbar's
  /// image button).
  bool get canAttach => _canAttach;

  /// The toolbar's image button and the slash menu's Image: images picked, saved as attachments and
  /// embedded at the caret, each on its own line.
  Future<void> pickImages() async {
    if (!_canAttach) return;
    final List<String> targets;
    try {
      targets = await widget.links!.pickImages();
    } on FileDialogUnavailable catch (e) {
      if (mounted) await showMessage(context, title: 'No file dialog', message: e.message);
      return;
    }
    if (mounted) insertEmbeds(targets, doc.selection.start);
  }

  /// Whether a photo can be taken into the note: images can go in, and there is a camera.
  bool get canTakePhoto => _canAttach && widget.links!.hasCamera;

  /// The toolbar's camera and the slash menu's Take photo (internal 1162): a
  /// photo taken with the camera, saved as an attachment and embedded at the caret on its own
  /// line, as a picked image is.
  Future<void> takePhoto() async {
    if (!canTakePhoto) return;
    final targets = await widget.links!.takePhoto();
    if (mounted) insertEmbeds(targets, doc.selection.start);
  }

  /// The slash menu's New canvas: a canvas made in the new-note folder, embedded at the caret, then
  /// opened in the tab (Back comes back to the note).
  Future<void> newCanvas() async {
    if (!_canAttach) return;
    final links = widget.links!;
    final path = await links.newCanvas();
    if (path == null) return;
    final target = await links.linkTextOf(path);
    if (!mounted) return;
    insertEmbeds([target], doc.selection.start);
    await links.openPath(path);
  }

  /// The slash menu's Embed canvas: one of the vault's canvases, picked in a dialog, embedded
  /// at the caret.
  Future<void> embedCanvas() async {
    if (!_canAttach) return;
    final target = await pickCanvas(context, widget.links!);
    if (mounted && target != null) insertEmbeds([target], doc.selection.start);
  }

  /// `![[target]]` for each of [targets] on its own line at [offset], the caret after them.
  void insertEmbeds(List<String> targets, int offset) {
    // Not into a grid table's cells (an embed takes its own line): after the table.
    final table = offset < doc.text.length && doc.gridOf(doc.blockAt(offset)) != null;
    final embed = embedEdit(doc, document.engine, targets, table ? doc.blockAt(offset).end : offset);
    final edit = embed == null ? null : tableGuard(doc, embed, across: false);
    if (edit == null || document.apply(edit) == null) return;
    edited();
  }

  /// [child] taking a tree row or another app's files dropped on it: embedded at the drop's
  /// line. On Linux a middle click's text too.
  Widget attachmentDropTarget(Widget child) => PrimarySelectionArea(
    selected: () => doc.text.substring(doc.selection.start, doc.selection.end),
    onPaste: _pastePrimary,
    child: _dropTarget(child),
  );

  /// A middle click on Linux: [text] where it was clicked, whatever is selected left alone.
  void _pastePrimary(String text, Offset global) {
    if (!canEdit) return;
    commands.select(TextSel.collapsed(offsetAtGlobal(global) ?? doc.text.length));
    focus();
    commands.replaceSelection(doc.withLineEndings(text));
  }

  Widget _dropTarget(Widget child) => ExternalDropRegion(
    enabled: _canAttach,
    onDrop: dropped,
    child: DragTarget<LibraryDrag>(
      onWillAcceptWithDetails: (d) => _canAttach && d.data.path.kind != VaultItemKind.folder,
      onAcceptWithDetails: (d) async {
        final at = offsetAtGlobal(d.offset) ?? doc.text.length;
        final target = await widget.links!.linkTextOf(d.data.path);
        if (mounted) insertEmbeds([target], at);
      },
      builder: (context, _, _) => child,
    ),
  );

  /// Another app's [drop] at [global]: its files saved and embedded, else its text inserted.
  Future<void> dropped(ExternalDrop drop, Offset global) async {
    final at = offsetAtGlobal(global) ?? doc.text.length;
    if (!drop.hasFiles) return _droppedText(drop.text, at);
    final files = await drop.readFiles();
    if (!mounted) return;
    // None could be read (gone, a folder): the drop's text, if it has some.
    if (files.isEmpty) return _droppedText(drop.text, at.clamp(0, doc.text.length));
    final targets = await widget.links!.attach(files);
    if (mounted) insertEmbeds(targets, at.clamp(0, doc.text.length));
  }

  void _droppedText(String? dropped, int at) {
    final text = dropped == null ? null : doc.withLineEndings(dropped);
    final edit = text == null
        ? null
        : tableGuard(doc, DocEdit(at, at, text, TextSel.collapsed(at + text.length)));
    if (edit == null || document.apply(edit) == null) return;
    edited();
  }
}
