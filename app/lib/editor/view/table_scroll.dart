import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A grid table that scrolls sideways when it can't fit: its cells wrap to fit the note's width,
/// and only when its longest words (or many columns) are wider than that does it scroll, its
/// columns then as wide as their text up to a comfortable width ([TableFit]). It moves by a
/// sideways swipe (a finger, a trackpad), a mouse's wheel with Shift (or a sideways wheel) and, on
/// a computer, a scrollbar always shown under it (a mouse's drag selects text, as in the rest of
/// the note). It fades out at an edge with more past it.
class TableScroll extends StatelessWidget {
  const TableScroll({super.key, required this.controller, required this.fit, required this.child});

  final ScrollController controller;

  /// What [child]'s columns are sized by ([TableFit.column]).
  final TableFit fit;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!constraints.hasBoundedWidth) return child;
      final scroll = SingleChildScrollView(
        key: const ValueKey('table-scroll'),
        controller: controller,
        scrollDirection: Axis.horizontal,
        child: Listener(
          onPointerSignal: _wheel,
          child: _AtLeastWide(width: constraints.maxWidth, fit: fit, child: child),
        ),
      );
      final faded = _EdgeFade(controller: controller, width: context.tokens.gap * 6, child: scroll);
      if (!AppScrollBehavior.isDesktop) return faded;
      return AppScrollBehavior.scrollbar(context, controller, faded, always: true);
    },
  );

  /// A wheel over the table: sideways deltas (a tilting wheel, macOS's Shift + wheel) move it,
  /// and so does an upright one with Shift held (Windows, Linux). Taken only when the table can
  /// move that way: otherwise the note scrolls.
  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !controller.hasClients) return;
    final d = event.scrollDelta;
    final mouse = event.kind == PointerDeviceKind.mouse;
    final delta = d.dx != 0 ? d.dx : (mouse && HardwareKeyboard.instance.isShiftPressed ? d.dy : 0.0);
    final p = controller.position;
    if (delta == 0 || (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent) == p.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) => p.pointerScroll(delta));
  }
}

/// How a table's columns share its width: the note's when it fits, else (it [scrolls]) each as wide
/// as its text, up to [most] before its cells wrap.
class TableFit {
  /// How wide a cell's text gets in a table that scrolls before it wraps, in points.
  static const line = 180.0;

  bool scrolls = false;
  double most = double.infinity;

  late final TableColumnWidth column = _FitColumn(this);
}

class _FitColumn extends IntrinsicColumnWidth {
  const _FitColumn(this.fit) : super(flex: 1);

  final TableFit fit;

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    final width = super.maxIntrinsicWidth(cells, containerWidth);
    if (!fit.scrolls || width <= fit.most) return width;
    // A longer word isn't broken.
    return math.max(fit.most, minIntrinsicWidth(cells, containerWidth));
  }
}

/// Its child as wide as [width]; when its narrowest layout (its minimum intrinsic width) is wider,
/// it [TableFit.scrolls] and is as wide as its columns then ask to be.
class _AtLeastWide extends SingleChildRenderObjectWidget {
  const _AtLeastWide({required this.width, required this.fit, super.child});

  final double width;
  final TableFit fit;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAtLeastWide(width, fit);

  @override
  void updateRenderObject(BuildContext context, _RenderAtLeastWide renderObject) => renderObject
    ..width = width
    ..fit = fit;
}

class _RenderAtLeastWide extends RenderProxyBox {
  _RenderAtLeastWide(this._width, this.fit);

  TableFit fit;

  double _width;
  set width(double value) {
    if (value == _width) return;
    _width = value;
    markNeedsLayout();
  }

  double get _wide {
    fit.scrolls = (child?.getMinIntrinsicWidth(double.infinity) ?? 0) > _width;
    return fit.scrolls ? child!.getMaxIntrinsicWidth(double.infinity) : _width;
  }

  BoxConstraints _inner(BoxConstraints c) {
    final wide = _wide;
    return BoxConstraints(minWidth: wide, maxWidth: wide, minHeight: c.minHeight, maxHeight: c.maxHeight);
  }

  @override
  double computeMinIntrinsicWidth(double height) => _wide;

  @override
  double computeMaxIntrinsicWidth(double height) => _wide;

  @override
  double computeMinIntrinsicHeight(double width) => child?.getMinIntrinsicHeight(_wide) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => child?.getMaxIntrinsicHeight(_wide) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(child?.getDryLayout(_inner(constraints)) ?? Size(_wide, 0));

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.constrain(Size(_width, 0));
      return;
    }
    c.layout(_inner(constraints), parentUsesSize: true);
    size = constraints.constrain(c.size);
  }
}

/// Its child (a sideways scroll view moved by [controller]) fading out over [width] at an edge with
/// more past it, less near the scroll's end.
class _EdgeFade extends SingleChildRenderObjectWidget {
  const _EdgeFade({required this.controller, required this.width, super.child});

  final ScrollController controller;
  final double width;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEdgeFade(controller, width);

  @override
  void updateRenderObject(BuildContext context, _RenderEdgeFade renderObject) => renderObject
    ..controller = controller
    ..width = width;
}

class _RenderEdgeFade extends RenderProxyBox {
  _RenderEdgeFade(this._controller, this.width);

  double width;

  ScrollController _controller;
  set controller(ScrollController value) {
    if (value == _controller) return;
    if (attached) {
      _controller.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _controller = value;
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _controller.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    markNeedsPaint(); // what is past the edges may have changed
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var before = 0.0, after = 0.0;
    if (_controller.hasClients && _controller.position.hasContentDimensions) {
      before = _controller.position.extentBefore.clamp(0, width);
      after = _controller.position.extentAfter.clamp(0, width);
    }
    if (size.width <= width * 2 || before < 1 && after < 1) {
      layer = null;
      return super.paint(context, offset);
    }
    const shown = Color(0xffffffff), gone = Color(0x00ffffff);
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    mask
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, 0),
        [if (before >= 1) gone else shown, shown, shown, if (after >= 1) gone else shown],
        [0, before / size.width, 1 - after / size.width, 1],
      )
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}
