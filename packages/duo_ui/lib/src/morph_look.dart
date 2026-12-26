import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Where a piece of a morph is: how far in (0 gone, 1 shown) and whether it is going.
typedef MorphPose = ({double shown, bool leaving});

/// A piece's pose at its animation's value and status (read at every tick).
typedef MorphPoser = MorphPose Function(Animation<double> animation);

/// The morph's look of [child]: faded, softened with [blurred], and scaled about [alignment] from [scaleFrom],
/// springing past full size and back on the way in, just shrinking on the way out. Read from
/// [animation] by [pose] at every tick, without a rebuild.
///
/// Drawn as an `Opacity` over a `Transform` over an `ImageFiltered` blur, in that order, but as a
/// `FadeTransition` is: while it moves it is a layer of its own, and a tick only changes that layer's
/// opacity, transform and blur, without painting [child] again (nor anything around it). [child] is painted
/// when it changes, when the motion starts and when the blur comes or goes. At rest (shown) it costs nothing and has no layer; gone, it paints
/// nothing. One shape from start to end: [child] keeps its state.
class MorphLook extends SingleChildRenderObjectWidget {
  const MorphLook({
    super.key,
    required this.animation,
    required this.pose,
    required this.scaleFrom,
    required this.alignment,
    required this.spring,
    this.blurred = true,
    required super.child,
  });

  final Animation<double> animation;
  final MorphPoser pose;
  final double scaleFrom;
  final Alignment alignment;

  /// The curve it scales up with coming in (going, it eases in).
  final Curve spring;

  /// Whether it comes out of a blur and goes into one (its own pieces only, never what is behind it).
  final bool blurred;

  /// The strongest blur, when gone.
  static const sigma = 6.0;

  @override
  RenderMorphLook createRenderObject(BuildContext context) => RenderMorphLook(
    animation: animation,
    pose: pose,
    scaleFrom: scaleFrom,
    alignment: alignment,
    spring: spring,
    blurred: blurred,
  );

  @override
  void updateRenderObject(BuildContext context, RenderMorphLook renderObject) => renderObject
    ..animation = animation
    ..pose = pose
    ..scaleFrom = scaleFrom
    ..alignment = alignment
    ..spring = spring
    ..blurred = blurred;
}

/// How a [MorphLook] draws its piece now.
typedef MorphLookNow = ({double opacity, double scale, double sigma});

/// [MorphLook]'s render object. [look] tells tests how it is drawn now.
class RenderMorphLook extends RenderProxyBox {
  RenderMorphLook({
    required Animation<double> animation,
    required MorphPoser pose,
    required double scaleFrom,
    required Alignment alignment,
    required Curve spring,
    required bool blurred,
  }) : _animation = animation,
       _poser = pose,
       _scaleFrom = scaleFrom,
       _alignment = alignment,
       _spring = spring,
       _blurred = blurred,
       // Set before RenderObject's constructor runs: it asks [isRepaintBoundary] already.
       _pose = _clamped(pose(animation)) {
    _made = true;
  }

  /// Off while RenderObject's constructor asks [isRepaintBoundary]: it takes a boundary then for
  /// one painted before, with its layer, and a look made while it moves that went still before
  /// its first paint failed Flutter's check (a tree row built as its folder opened).
  bool _made = false;

  Animation<double> _animation;
  set animation(Animation<double> value) {
    if (identical(value, _animation)) return;
    if (attached) _unlisten();
    _animation = value;
    if (attached) _listen();
    _tick();
  }

  MorphPoser _poser;
  set pose(MorphPoser value) {
    _poser = value;
    _tick();
  }

  double _scaleFrom;
  set scaleFrom(double value) {
    if (value == _scaleFrom) return;
    _scaleFrom = value;
    _moved();
  }

  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    _moved();
  }

  Curve _spring;
  set spring(Curve value) {
    if (value == _spring) return;
    _spring = value;
    _moved();
  }

  bool _blurred;
  set blurred(bool value) {
    if (value == _blurred) return;
    _blurred = value;
    if (_moving) markNeedsPaint();
  }

  MorphPose _pose;

  /// The look now: how opaque, how big, how blurred.
  MorphLookNow get look => (opacity: Curves.easeOut.transform(_pose.shown), scale: _scale, sigma: _sigma);

  MorphPose _read() => _clamped(_poser(_animation));

  static MorphPose _clamped(MorphPose p) => (shown: p.shown.clamp(0.0, 1.0), leaving: p.leaving);

  bool get _moving => _pose.shown > 0 && _pose.shown < 1;

  /// As an `Opacity` of the same opacity: 0 draws nothing and leaves it out of semantics.
  int get _alpha => ui.Color.getAlphaFromOpacity(Curves.easeOut.transform(_pose.shown));

  double get _scale {
    final shown = _pose.shown;
    if (shown >= 1) return 1;
    final curve = _pose.leaving ? Curves.easeIn : _spring;
    return _scaleFrom + (1 - _scaleFrom) * curve.transform(shown);
  }

  double get _sigma {
    final s = _blurred ? (1 - _pose.shown) * MorphLook.sigma : 0.0;
    return s >= 0.05 ? s : 0;
  }

  ui.ImageFilter _blur(double sigma) => ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);

  /// Scaled about the alignment's point.
  Matrix4 get _transform {
    final s = _scale, at = _alignment.alongSize(size);
    return Matrix4.diagonal3Values(s, s, 1)..setTranslationRaw(at.dx * (1 - s), at.dy * (1 - s), 0);
  }

  void _listen() {
    _animation
      ..addListener(_tick)
      ..addStatusListener(_statusTick);
  }

  void _unlisten() {
    _animation
      ..removeListener(_tick)
      ..removeStatusListener(_statusTick);
  }

  void _statusTick(AnimationStatus _) => _tick();

  /// A new pose: its layer's settings change, [child] is painted again only when the layers do.
  void _tick() {
    final next = _read();
    if (next == _pose) return;
    final wasMoving = _moving, wasBlurred = _sigma > 0, wasSeen = _alpha > 0;
    _pose = next;
    if (wasSeen != _alpha > 0) markNeedsSemanticsUpdate();
    if (wasMoving != _moving) {
      markNeedsCompositingBitsUpdate();
      return markNeedsPaint();
    }
    if (!_moving || wasBlurred != _sigma > 0) return markNeedsPaint();
    markNeedsCompositedLayerUpdate();
  }

  void _moved() {
    if (_moving) markNeedsCompositedLayerUpdate();
  }

  @override
  bool get isRepaintBoundary => _made && _moving;

  @override
  bool get alwaysNeedsCompositing => _moving;

  @override
  OffsetLayer updateCompositedLayer({required covariant OpacityLayer? oldLayer}) {
    final layer = (oldLayer ?? OpacityLayer())..alpha = _alpha;
    // The layers [paint] made inside it: a repaint boundary paints at zero, so the transform is
    // the one [paint] gave.
    _transformLayer.layer?.transform = _transform;
    final sigma = _sigma;
    if (sigma > 0) _blurLayer.layer?.imageFilter = _blur(sigma);
    return layer;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen();
    _tick();
  }

  @override
  void detach() {
    _unlisten();
    super.detach();
  }

  @override
  void dispose() {
    _dropLayers();
    super.dispose();
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (child != null && _alpha > 0) visitor(child!);
  }

  /// Taps inside its box reach [child] as drawn (scaled), as a `Transform`'s do.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_pose.shown >= 1) return super.hitTestChildren(result, position: position);
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => super.hitTestChildren(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_pose.shown < 1) transform.multiply(_transform);
    super.applyPaintTransform(child, transform);
  }

  /// While it moves (inside its own opacity layer): a transform layer, then a blur layer.
  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || !_moving) {
      _dropLayers();
      if (child != null && _pose.shown >= 1) context.paintChild(child, offset);
      return;
    }
    _transformLayer.layer = context.pushTransform(true, offset, _transform, (context, offset) {
      final sigma = _sigma;
      if (sigma == 0) {
        _blurLayer.layer = null;
        return context.paintChild(child, offset);
      }
      final blur = (_blurLayer.layer ??= ImageFilterLayer())..imageFilter = _blur(sigma);
      context.pushLayer(blur, (context, offset) => context.paintChild(child, offset), offset);
    }, oldLayer: _transformLayer.layer);
  }

  void _dropLayers() {
    _transformLayer.layer = null;
    _blurLayer.layer = null;
  }

  final _transformLayer = LayerHandle<TransformLayer>();
  final _blurLayer = LayerHandle<ImageFilterLayer>();
}
