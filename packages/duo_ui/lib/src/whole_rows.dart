import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A box over a list that scrolls ([child]), ending on a whole row: where more rows than fit would cut
/// the last one, the list is a little shorter and the box's end stays empty. The rows are the
/// [WholeRow]s in it; they are looked at each time this is built.
class WholeRows extends SingleChildRenderObjectWidget {
  const WholeRows({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeRows();

  // Its rows can be others now; the list itself, as large as before, wouldn't say.
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => renderObject.markNeedsLayout();
}

/// A row a [WholeRows] doesn't cut.
class WholeRow extends SingleChildRenderObjectWidget {
  const WholeRow({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeRow();
}

/// How tall a list of [rows] (where each starts and ends) is in [room] with none of them cut; [room]
/// itself when all fit, or none does.
double wholeRowsEnd(List<(double, double)> rows, double room) {
  if (rows.every((row) => row.$2 <= room)) return room;
  var best = 0.0;
  for (final (_, end) in rows) {
    if (end <= best || end > room) continue;
    if (rows.every((row) => row.$2 <= end || row.$1 >= end)) best = end;
  }
  return best > 0 ? best : room;
}

class _RenderWholeRow extends RenderProxyBox {
  /// Its size for the box over the list, which isn't its parent.
  double height = 0;

  @override
  void performLayout() {
    super.performLayout();
    height = size.height;
  }
}

class _RenderWholeRows extends RenderProxyBox {
  @override
  void performLayout() {
    size = constraints.biggest;
    final box = BoxConstraints.tight(size);
    child!.layout(box);
    final end = wholeRowsEnd(_rows(), size.height);
    if (end < size.height) child!.layout(box.copyWith(minHeight: end, maxHeight: end));
  }

  List<(double, double)> _rows() {
    final rows = <(double, double)>[];
    void visit(RenderObject object, RenderObject? list) {
      if (object is _RenderWholeRow && list != null) {
        final top = MatrixUtils.transformPoint(object.getTransformTo(list), Offset.zero).dy;
        rows.add((top, top + object.height));
        return;
      }
      // What scrolls: its place in there, however far it is scrolled.
      object.visitChildren((c) => visit(c, list ?? (object is RenderAbstractViewport ? c : null)));
    }

    visit(child!, null);
    return rows;
  }
}
