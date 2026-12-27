import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart' show VaultItemKind;

import '../../design/design.dart' show Notices, showMessage;
import '../../platform/external_drop.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/primary_selection.dart';
import '../../workspace/workspace.dart';
import '../document/text_buffer.dart';
import '../model/editor_doc.dart';
import '../model/keyboard_rules.dart';
import '../model/table_input.dart' show tableGuard;
import '../model/text_sel.dart';
import 'canvas_picker.dart';
import 'drop_line.dart';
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
  Rect? caretRect(int offset);
  Rect? blockBounds(int id);
  void autoScroll(Offset point, VoidCallback onTick);
  void stopAutoScroll();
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
    final edit = embedEdit(doc, document.engine, targets, fileLanding(doc, offset).offset);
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

  // MARK: Drops

  /// Where a drag over the note would land, marked by a line.
  final dropLine = DropLineController();

  String get _place => widget.compact ? 'this card' : 'this note';

  DropHint? _hint(ExternalDrag drag) {
    if (widget.links == null) return null;
    if (!document.canEdit) return const DropHint.refused('This vault is read-only');
    if (!canEdit) return DropHint.refused('Switch to Live to add to $_place');
    return addHint(drag, _place, text: 'Insert the text');
  }

  Widget _dropTarget(Widget child) => DropLine(
    controller: dropLine,
    child: ExternalDropRegion(
      hint: _hint,
      onOver: (drag, global) => _dragOver(global, isText: drag.isText),
      onLeave: _dragLeft,
      onDrop: dropped,
      child: DragTarget<LibraryDrag>(
        onWillAcceptWithDetails: (d) => _canAttach && d.data.path.kind != VaultItemKind.folder,
        onMove: (d) => _dragOver(d.offset),
        onLeave: (_) => _dragLeft(),
        onAcceptWithDetails: (d) async {
          _dragLeft();
          final at = _spot(offsetAtGlobal(d.offset) ?? doc.text.length);
          final target = await widget.links!.linkTextOf(d.data.path);
          if (mounted) insertEmbeds([target], at());
        },
        builder: (context, _, _) => child,
      ),
    ),
  );

  /// Marks where a drop at [global] would land; near the page's edge it scrolls.
  void _dragOver(Offset global, {bool isText = false}) {
    if (!_canAttach) return;
    _markDrop(global, isText: isText);
    autoScroll(global, () => _markDrop(global, isText: isText));
  }

  void _dragLeft() {
    stopAutoScroll();
    dropLine.hide();
  }

  void _markDrop(Offset global, {required bool isText}) {
    final under = offsetAtGlobal(global) ?? doc.text.length;
    if (isText) return dropLine.caret(caretRect(under));
    final landing = fileLanding(doc, under), block = doc.blockAt(under), bounds = blockBounds(block.id);
    if (bounds == null) return dropLine.hide();
    final line = landing.offset == block.end ? null : caretRect(landing.offset);
    dropLine.across(bounds, y: landing.below ? line?.bottom ?? bounds.bottom : line?.top ?? bounds.top);
  }

  /// [offset] as a place that stays with its line while the note changes: files take a while.
  int Function() _spot(int offset) {
    final block = doc.blockAt(offset.clamp(0, doc.text.length)), within = offset - block.start;
    return () {
      for (final b in doc.blocks) {
        if (b.id == block.id) return (b.start + within).clamp(b.start, b.end);
      }
      return offset.clamp(0, doc.text.length);
    };
  }

  /// Another app's [drop] at [global]: its files saved and embedded (one that can't be shown is a
  /// link), else its text inserted.
  Future<void> dropped(ExternalDrop drop, Offset global) async {
    final links = widget.links!, at = _spot(offsetAtGlobal(global) ?? doc.text.length);
    final result = await takeDrop(Notices.of(context), drop, place: _place, save: links.attach);
    if (result.text case final text? when mounted) return _droppedText(text, at());
    final paragraphs = [
      for (final path in result.added)
        '${path.kind == VaultItemKind.other ? '' : '!'}[[${await links.linkTextOf(path)}]]',
    ];
    if (!mounted) return;
    final edit = paragraphsEdit(doc, document.engine, paragraphs, fileLanding(doc, at()).offset);
    if (edit == null || document.apply(edit) == null) return;
    edited();
  }

  void _droppedText(String dropped, int at) {
    final text = doc.withLineEndings(dropped);
    final edit = tableGuard(doc, DocEdit(at, at, text, TextSel.collapsed(at + text.length)));
    if (edit == null || document.apply(edit) == null) return;
    edited();
  }

  @override
  void dispose() {
    dropLine.dispose();
    super.dispose();
  }
}
