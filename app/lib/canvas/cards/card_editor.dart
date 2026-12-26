import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../editor/editor.dart';
import '../../ink/canvas_palette.dart';
import '../document/canvas_document.dart';
import 'canvas_card.dart';

/// A text card's Markdown as the block editor edits it: each change goes into the canvas as
/// part of the editing gesture (one undo step on the board when it ends), saved after a pause.
class CardText extends TextBuffer {
  CardText(this.canvas, this.id, String text) : super(text: text);

  final CanvasDocument canvas;
  final String id;

  @override
  bool get canEdit => canvas.canEdit && canvas.doc?.node(id) != null;

  @override
  void edited() {
    final board = canvas.doc;
    if (board == null) return;
    // Typed during a recording: when, unless it was typed in one before (CANVAS.md §4).
    final now = canvas.recordingNow;
    canvas.update(
      board.update(id, (n) {
        final typed = n.copyWith(content: TextContent(doc.text));
        return now == null || n.recorded != null ? typed : typed.withRecorded(now);
      }),
      save: true,
    );
  }

  @override
  Future<void> flush() => canvas.flush();
}

/// The text card [id] being edited in place (CANVAS.md §3 "Editing a card"): the note editor
/// on a compact page inside the card. It takes the keyboard after the frame that opened it
/// (the tap that started editing never types).
class CardEditor extends StatefulWidget {
  const CardEditor({super.key, required this.document, required this.id, required this.palette});

  final CanvasDocument document;
  final String id;
  final CanvasPalette palette;

  @override
  State<CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends State<CardEditor> {
  late final CardText _text = () {
    final text = widget.document.doc?.node(widget.id)?.text ?? '';
    return CardText(widget.document, widget.id, text)..select(TextSel.collapsed(text.length));
  }();
  final _scroll = ScrollController();
  final _editor = GlobalKey<NoteEditorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editor.currentState?.focus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.document.doc?.node(widget.id);
    return CardSurface(
      palette: widget.palette,
      color: widget.palette.color(node?.color),
      child: NoteEditor(
        key: _editor,
        document: _text,
        controller: _scroll,
        links: WorkspaceLinks(ProviderScope.containerOf(context, listen: false), widget.document.path),
        compact: true,
      ),
    );
  }
}

/// The note of a note card edited in place: the same open document as the note's own tab
/// (its edits are saved to the note, not the canvas), on a compact page inside the card, under
/// the card's title strip ([strip]).
class NoteCardEditor extends ConsumerStatefulWidget {
  const NoteCardEditor({
    super.key,
    required this.path,
    required this.palette,
    required this.color,
    required this.strip,
    this.editing = true,
    this.onFocus,
  });

  final VaultPath path;
  final CanvasPalette palette;
  final Color? color;
  final Widget Function(Widget body) strip;

  /// Being edited: the note takes the keyboard (when it opens, or when it starts being
  /// edited). Not edited (a live card, selected): it scrolls, and a tap in it types.
  final bool editing;

  /// The note took the keyboard (a tap in it).
  final VoidCallback? onFocus;

  @override
  ConsumerState<NoteCardEditor> createState() => _NoteCardEditorState();
}

class _NoteCardEditorState extends ConsumerState<NoteCardEditor> {
  final _scroll = ScrollController();
  final _editor = GlobalKey<NoteEditorState>();
  bool _focused = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(NoteCardEditor old) {
    super.didUpdateWidget(old);
    if (widget.editing && !old.editing) _focused = false; // edited now (Edit, Return): focus it
  }

  @override
  Widget build(BuildContext context) {
    final document = ref.watch(noteDocumentProvider(widget.path)).value;
    if (document != null && widget.editing && !_focused) {
      _focused = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final editor = _editor.currentState;
        if (mounted && editor != null && !editor.hasFocus) editor.focus();
      });
    }
    return CardSurface(
      palette: widget.palette,
      color: widget.color,
      child: widget.strip(
        document == null
            ? const SizedBox.shrink()
            : Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (focused) {
                  if (focused) widget.onFocus?.call();
                },
                child: NoteEditor(
                  key: _editor,
                  document: document,
                  controller: _scroll,
                  links: WorkspaceLinks(ProviderScope.containerOf(context, listen: false), widget.path),
                  compact: true,
                ),
              ),
      ),
    );
  }
}
