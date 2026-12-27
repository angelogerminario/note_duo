import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/external_drop.dart';
import '../../surface/board_viewport.dart';
import '../../workspace/workspace.dart';
import 'board_actions.dart';
import 'board_adds.dart';
import 'board_commands.dart';
import 'board_selection.dart';

/// Files, the file list's rows and text dropped on the board become cards where they are let go, their
/// outlines drawn there meanwhile (internal 1983).
mixin BoardDrops<T extends StatefulWidget> on BoardActions<T> {
  /// Saves files dropped from another app; null: this board takes none.
  Future<ImportResult> Function(List<OutsideFile> files)? get saveFiles;

  final _area = GlobalKey();
  final _outlines = ValueNotifier<List<CanvasRect>>(const []);

  /// Outlines drawn at most: a hundred files' would fill the window.
  static const _mostOutlines = 12;

  /// The cards a drop would make now, in canvas points.
  List<CanvasRect> get dropOutlines => _outlines.value;

  @override
  void dispose() {
    _outlines.dispose();
    super.dispose();
  }

  /// [child] (the board without its toolbar) taking drops.
  Widget dropArea(Widget child) => ExternalDropRegion(
    key: _area,
    enabled: saveFiles != null,
    hint: (drag) => document.canEdit
        ? addHint(drag, 'this canvas', text: 'Add as a card')
        : const DropHint.refused('This canvas can’t be changed'),
    onOver: (drag, global) => _over(global, files: drag.isText ? 0 : drag.files ?? 1),
    onLeave: _clear,
    onDrop: _dropped,
    child: DragTarget<LibraryDrag>(
      onWillAcceptWithDetails: (d) => document.canEdit && d.data.path.kind != VaultItemKind.folder,
      onMove: (d) => _over(d.offset, files: 1),
      onLeave: (_) => _clear(),
      onAcceptWithDetails: (d) {
        final at = _pointAt(d.offset);
        _clear();
        if (at != null) _add([fileCardAt(at, d.data.path.value)]);
      },
      builder: (context, _, _) => CustomPaint(
        foregroundPainter: _Outlines(
          _outlines,
          viewport,
          color: context.theme.colors.primary,
          corner: context.tokens.cornerAt(10),
        ),
        child: child,
      ),
    ),
  );

  CanvasPoint? _pointAt(Offset global) {
    final box = _area.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final at = viewport.toWorld(box.globalToLocal(global));
    return CanvasPoint(at.dx, at.dy);
  }

  /// [files] 0: text.
  void _over(Offset global, {required int files}) {
    final at = _pointAt(global);
    if (at == null) return _clear();
    _outlines.value = files == 0
        ? [boxAt(at, CanvasMetrics.textCardSize)]
        : fileCardBoxes(at, files.clamp(1, _mostOutlines));
  }

  void _clear() => _outlines.value = const [];

  Future<void> _dropped(ExternalDrop drop, Offset global) async {
    final at = _pointAt(global) ?? viewCenter;
    final result = await takeDrop(Notices.of(context), drop, place: 'this canvas', save: saveFiles!);
    if (!mounted) return;
    if (result.text case final text?) return _add([pastedTextCard(text, at)]);
    final boxes = fileCardBoxes(at, result.added.length);
    _add([
      for (final (i, path) in result.added.indexed)
        CanvasNode(content: FileContent(path.value), frame: boxes[i]),
    ]);
  }

  /// [cards] on the board as one undo step, selected.
  void _add(List<CanvasNode> cards) {
    if (cards.isEmpty) return;
    endEditing(); // while a card is edited the board takes no other change
    if (!document.apply((doc) => cards.fold(doc, (doc, card) => doc.add(card)))) return;
    board.selection = CanvasSelection(nodes: {for (final card in cards) card.id});
    focusBoard();
  }
}

class _Outlines extends CustomPainter {
  _Outlines(this.outlines, this.viewport, {required this.color, required this.corner})
    : super(repaint: Listenable.merge([outlines, viewport]));

  final ValueNotifier<List<CanvasRect>> outlines;
  final BoardViewport viewport;
  final Color color;
  final Radius corner;

  @override
  void paint(Canvas canvas, Size size) {
    if (outlines.value.isEmpty) return;
    final fill = Paint()..color = color.withValues(alpha: 0.08);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.clipRect(Offset.zero & size);
    for (final box in outlines.value) {
      final card = RRect.fromRectAndRadius(
        Rect.fromPoints(
          viewport.toScreen(Offset(box.left, box.top)),
          viewport.toScreen(Offset(box.right, box.bottom)),
        ),
        corner * viewport.scale,
      );
      canvas
        ..drawRRect(card, fill)
        ..drawRRect(card, line);
    }
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Outlines old) => old.viewport != viewport || old.color != color || old.corner != corner;
}
