import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// Where a drop on the note would land, for [DropLine] to draw.
final class DropLineController {
  final _key = GlobalKey();
  final _mark = ValueNotifier<Rect?>(null);

  /// The mark in the page; null: none.
  Rect? get mark => _mark.value;

  /// A line across [bounds] at [y] (both the window's).
  void across(Rect bounds, {required double y}) =>
      _show(Rect.fromLTRB(bounds.left, y, bounds.right, y), const Size(0, 2));

  /// The caret at [rect], for text.
  void caret(Rect? rect) => rect == null ? hide() : _show(rect, const Size(2, 0));

  void hide() => _mark.value = null;

  void _show(Rect global, Size thick) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return hide();
    final from = box.globalToLocal(global.topLeft), to = box.globalToLocal(global.bottomRight);
    _mark.value = Rect.fromCenter(
      center: Rect.fromPoints(from, to).center,
      width: thick.width == 0 ? to.dx - from.dx : thick.width,
      height: thick.height == 0 ? to.dy - from.dy : thick.height,
    );
  }

  void dispose() => _mark.dispose();
}

/// [child] (the note's page) with [controller]'s mark over it.
class DropLine extends StatelessWidget {
  const DropLine({super.key, required this.controller, required this.child});

  final DropLineController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: controller._key,
    foregroundPainter: _DropMark(controller._mark, context.theme.colors.primary),
    child: child,
  );
}

class _DropMark extends CustomPainter {
  _DropMark(this.mark, this.color) : super(repaint: mark);

  final ValueNotifier<Rect?> mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = mark.value;
    if (rect == null) return;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1)), Paint()..color = color);
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_DropMark old) => old.mark != mark || old.color != color;
}
