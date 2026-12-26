import 'dart:ui' as ui show Gradient;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [child] cut after [height] when it is clearly higher, fading into [fade], with [button] under it;
/// [whole]: all of it, the button at its end. One that fits has no button. What it takes is settled
/// in its layout: nothing shows and jumps a frame later.
class CutShort extends SlottedMultiChildRenderObjectWidget<CutShortPart, RenderBox> {
  const CutShort({
    super.key,
    required this.height,
    required this.whole,
    required this.fade,
    required this.button,
    required this.child,
  });

  final double height;
  final bool whole;
  final Color fade;
  final Widget button, child;

  @override
  Iterable<CutShortPart> get slots => CutShortPart.values;

  @override
  Widget childForSlot(CutShortPart slot) => switch (slot) {
    CutShortPart.child => child,
    CutShortPart.button => button,
  };

  @override
  RenderCutShort createRenderObject(BuildContext context) => RenderCutShort(height, whole, fade);

  @override
  void updateRenderObject(BuildContext context, RenderCutShort renderObject) => renderObject
    ..height = height
    ..whole = whole
    ..fade = fade;
}

/// What [CutShort] lays out.
enum CutShortPart { child, button }

class RenderCutShort extends RenderBox with SlottedContainerRenderObjectMixin<CutShortPart, RenderBox> {
  RenderCutShort(this._height, this._whole, this._fade);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  bool _whole;
  set whole(bool value) {
    if (value == _whole) return;
    _whole = value;
    markNeedsLayout();
  }

  Color _fade;
  set fade(Color value) {
    if (value == _fade) return;
    _fade = value;
    markNeedsPaint();
  }

  /// How much higher than its cut a child must be: two more lines are shown, not hidden.
  static const _worth = 1.3;

  bool _long = false;
  double _shown = 0;

  RenderBox get _child => childForSlot(CutShortPart.child)!;
  RenderBox get _button => childForSlot(CutShortPart.button)!;

  bool get _cut => _long && !_whole;

  BoxConstraints _inner(BoxConstraints c) => BoxConstraints(minWidth: c.maxWidth, maxWidth: c.maxWidth);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final inner = _inner(constraints), child = _child.getDryLayout(inner);
    if (child.height <= _height * _worth) return constraints.constrain(child);
    final button = _button.getDryLayout(inner);
    return constraints.constrain(Size(child.width, (_whole ? child.height : _height) + button.height));
  }

  @override
  void performLayout() {
    final inner = _inner(constraints);
    final child = _child..layout(inner, parentUsesSize: true);
    final button = _button..layout(inner, parentUsesSize: true);
    _long = child.size.height > _height * _worth;
    _shown = _cut ? _height : child.size.height;
    (button.parentData! as BoxParentData).offset = Offset(0, _shown);
    size = constraints.constrain(Size(child.size.width, _shown + (_long ? button.size.height : 0)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_cut) {
      context.paintChild(_child, offset);
    } else {
      final shown = Offset.zero & Size(size.width, _shown);
      context.pushClipRect(needsCompositing, offset, shown, (context, offset) {
        context.paintChild(_child, offset);
        // Inside its card's border.
        final r = Rect.fromLTRB(1, _shown * 0.7, size.width - 1, _shown).shift(offset);
        final colors = [_fade.withValues(alpha: 0), _fade];
        context.canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, colors));
      });
    }
    if (_long) context.paintChild(_button, offset + Offset(0, _shown));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (position.dy >= _shown) {
      return _long &&
          result.addWithPaintOffset(
            offset: Offset(0, _shown),
            position: position,
            hitTest: (result, at) => _button.hitTest(result, position: at),
          );
    }
    return _child.hitTest(result, position: position);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    visitor(_child);
    if (_long) visitor(_button);
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _cut && child == _child ? Offset.zero & Size(size.width, _shown) : null;
}
