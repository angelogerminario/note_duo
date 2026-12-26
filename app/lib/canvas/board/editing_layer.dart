import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../cards/canvas_card.dart';
import '../cards/card_editor.dart';
import '../cards/card_strip.dart';
import '../cards/web_page.dart';
import '../document/canvas_document.dart';
import 'board_grabs.dart';
import 'board_live.dart';
import 'board_selection.dart';
import 'label_field.dart';

/// What is edited or live over the board, in screen space with its own pointers, scaled to its
/// card ([liveCard]): a text card's editor, a note card's note (selected: it scrolls, a tap
/// types and starts editing, [onEdit]), a web card's page while it is selected (the board's
/// own, moved here by its key; ← and ↻ in its strip), or the field of the label being typed.
/// A note's and a page's title strip stays, its buttons its own (the ↗: [onOpen]); the rest
/// of the strip and the corner handles of a card not edited are the board's ([liveHoles]): a
/// drag there moves or resizes the card.
class EditingLayer extends StatefulWidget {
  const EditingLayer({
    super.key,
    required this.document,
    required this.board,
    required this.viewport,
    required this.palette,
    required this.label,
    required this.pages,
    required this.onDone,
    required this.onOpen,
    required this.onEdit,
  });

  final CanvasDocument document;
  final BoardState board;
  final BoardViewport viewport;
  final CanvasPalette palette;

  /// The label being typed, while [BoardState.labelEditing] is set.
  final TextEditingController? Function() label;

  /// The keys of the board's web pages.
  final WebPageKeys pages;
  final VoidCallback onDone;
  final ValueChanged<CanvasNode> onOpen;

  /// A live note card's note took the keyboard (a tap in it): it is edited.
  final ValueChanged<String> onEdit;

  @override
  State<EditingLayer> createState() => _EditingLayerState();
}

class _EditingLayerState extends State<EditingLayer> {
  /// The editor of the card shown (kept while the card, the palette and whether it is edited
  /// are the same).
  (String, CanvasPalette, bool, Widget)? _editor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.viewport, widget.board, widget.document]),
    builder: (_, _) => Stack(children: [?_content()]),
  );

  Widget? _content() {
    final doc = widget.document.doc, board = widget.board, viewport = widget.viewport;
    if (doc == null) return null;
    if ((board.labelEditing, widget.label()) case (final target?, final field?)) {
      final r = labelFieldRect(doc, target, viewport);
      if (r == null) return null;
      return Positioned(
        left: r.left,
        top: r.top,
        width: r.width,
        child: LabelField(
          key: ValueKey('label-${target.id}'),
          controller: field,
          group: target.group,
          palette: widget.palette,
          onDone: widget.onDone,
        ),
      );
    }
    final id = liveCard(doc, board, viewport.scale);
    final node = id == null ? null : doc.node(id);
    if (id == null || node == null) return null;
    final frame = board.overflow.frameOf(node), palette = widget.palette, editing = board.editing == id;
    final editor = switch (_editor) {
      (final i, final p, final e, final w) when i == id && p == palette && e == editing => w,
      _ => _editorOf(node, editing: editing),
    };
    if (editor == null) return null;
    _editor = (id, palette, editing, editor);
    final origin = viewport.toScreen(Offset(frame.left, frame.top));
    final s = viewport.scale;
    return Positioned(
      left: origin.dx,
      top: origin.dy,
      width: frame.width * s,
      height: frame.height * s,
      child: HitHoles(
        holes: [for (final hole in liveHoles(node, board, viewport)) hole.shift(-origin)],
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(width: frame.width, height: frame.height, child: editor),
        ),
      ),
    );
  }
}

extension on _EditingLayerState {
  Widget? _editorOf(CanvasNode node, {required bool editing}) {
    final palette = widget.palette, id = node.id;
    return switch (node.content) {
      TextContent() => CardEditor(
        key: ValueKey('card-editor-$id'),
        document: widget.document,
        id: id,
        palette: palette,
      ),
      FileContent(:final path) when VaultPath(path).kind == VaultItemKind.note => NoteCardEditor(
        key: ValueKey('note-card-editor-$id'),
        path: VaultPath(path),
        palette: palette,
        color: palette.color(node.color),
        editing: editing,
        onFocus: () => widget.onEdit(id),
        strip: (body) => CardStrip(
          node: node,
          viewport: widget.viewport,
          palette: palette,
          color: palette.color(node.color),
          onOpen: () => widget.onOpen(node),
          child: body,
        ),
      ),
      LinkContent() => CanvasCard(
        node: node,
        palette: palette,
        viewport: widget.viewport,
        page: widget.pages.of(id),
        onOpen: () => widget.onOpen(node),
        browsing: true,
      ),
      _ => null,
    };
  }
}
