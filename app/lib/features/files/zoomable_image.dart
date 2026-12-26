import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// [transform] moved so that [content] (its box in the viewer at scale 1) stays where Photos
/// keeps a picture in a [viewport]: along a side it doesn't fill it sits in the middle; along
/// one it overfills, its edges stay at or past the viewport's (no empty band to pan into). [room]:
/// what is kept free on each side (bars over the viewport).
Matrix4 clampedTransform(
  Matrix4 transform,
  Rect content,
  Size viewport, [
  EdgeInsets room = EdgeInsets.zero,
]) {
  final scale = transform.getMaxScaleOnAxis();
  final moved = transform.getTranslation();
  double along(double start, double extent, double translation, double low, double high) {
    final size = extent * scale;
    if (size <= high - low) return (low + high - size) / 2 - start * scale;
    return translation.clamp(high - (start + extent) * scale, low - start * scale);
  }

  final free = room.deflateRect(Offset.zero & viewport);

  return Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(
    along(content.left, content.width, moved.x, free.left, free.right),
    along(content.top, content.height, moved.y, free.top, free.bottom),
    0,
  );
}

/// Whether two transforms are the same, give or take rounding.
bool _same(Matrix4 a, Matrix4 b) {
  for (var i = 0; i < 16; i++) {
    if ((a.storage[i] - b.storage[i]).abs() > 1e-6) return false;
  }
  return true;
}

/// The zoom of the picture shown, for the buttons and keys of its page.
class ImageZoom extends ChangeNotifier {
  _ZoomableImageState? _image;

  /// How much the picture grew or shrank to fit.
  double fitted = 1;

  double get _now => _image?._transform.value.getMaxScaleOnAxis() ?? 1;

  /// Its zoom from its own size.
  double get scale => fitted * _now;

  /// Whole in its page.
  bool get fits => _now < 1.001;

  void by(double factor) => _image?._zoomBy(factor);
  void fit() => _image?._zoomTo(Matrix4.identity());

  void _changed() => outsideFrame(() {
    if (hasListeners) notifyListeners();
  });
}

/// A picture to look at, as Photos shows one: [child] sits in the middle at its own size, smaller
/// to fit (or grown to fit when [fill], an SVG); pinching zooms, panning moves it only while it is
/// zoomed, a double tap zooms in around the tap (or back out), and a change of the space (a
/// rotation, a fold, a window resized) fits it again.
class ZoomableImage extends StatefulWidget {
  const ZoomableImage({
    super.key,
    required this.child,
    this.fill = false,
    this.room = EdgeInsets.zero,
    this.label,
    this.onZoomed,
    this.onTap,
    this.zoom,
  });

  final Widget child;
  final bool fill;

  /// Kept free on each side of the fitted picture; a zoomed one goes under it.
  final EdgeInsets room;

  /// What it is, for VoiceOver (the file's name).
  final String? label;

  /// Told when it is zoomed in, and when it fits again.
  final ValueChanged<bool>? onZoomed;

  /// A tap, once it is no double tap.
  final VoidCallback? onTap;

  /// Zooms it from outside.
  final ImageZoom? zoom;

  /// The most it zooms, from its fitted size.
  static const maxScale = 8.0;

  /// A double tap's zoom, from its fitted size.
  static const tapScale = 2.5;

  @override
  State<ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<ZoomableImage> with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  final _content = GlobalKey();
  late final _zoom = AnimationController(vsync: this);
  Animation<Matrix4>? _zooming;
  Size? _viewport;
  EdgeInsets? _room;
  Offset _tapAt = Offset.zero;
  var _clamping = false, _zoomed = false;

  @override
  void initState() {
    super.initState();
    widget.zoom?._image = this;
    _transform.addListener(_keepInPlace);
    _zoom.addListener(() {
      if (_zooming case final zooming?) _transform.value = zooming.value;
    });
  }

  @override
  void didUpdateWidget(ZoomableImage old) {
    super.didUpdateWidget(old);
    if (old.zoom == widget.zoom) return;
    if (old.zoom?._image == this) old.zoom!._image = null;
    widget.zoom?._image = this;
    widget.zoom?._changed();
  }

  @override
  void dispose() {
    if (widget.zoom?._image == this) widget.zoom!._image = null;
    _zoom.dispose();
    _transform.dispose();
    super.dispose();
  }

  /// The child's box at scale 1, in the middle of the viewport (grown or shrunk to fit it
  /// when [ZoomableImage.fill]).
  Rect? get _contentRect {
    final viewport = _viewport;
    var size = _content.currentContext?.size;
    if (viewport == null || size == null || size.isEmpty) return null;
    final free = widget.room.deflateRect(Offset.zero & viewport);
    if (widget.fill) size = size * math.min(free.width / size.width, free.height / size.height);
    return Rect.fromCenter(center: free.center, width: size.width, height: size.height);
  }

  void _keepInPlace() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.001;
    if (zoomed != _zoomed) {
      _zoomed = zoomed;
      widget.onZoomed?.call(zoomed);
    }
    widget.zoom?._changed();
    final content = _contentRect;
    if (_clamping || content == null) return;
    final kept = clampedTransform(_transform.value, content, _viewport!, widget.room);
    if (_same(kept, _transform.value)) return;
    _clamping = true;
    _transform.value = kept;
    _clamping = false;
  }

  void _zoomTo(Matrix4 target) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _transform.value = target;
      return;
    }
    _zooming = Matrix4Tween(
      begin: _transform.value.clone(),
      end: target,
    ).animate(CurvedAnimation(parent: _zoom, curve: Motion.ease));
    _zoom
      ..duration = context.motion(Motion.sheet)
      ..forward(from: 0);
  }

  /// Zooms by [factor] around the middle; back to fitted at least.
  void _zoomBy(double factor) {
    final content = _contentRect, viewport = _viewport;
    if (content == null || viewport == null) return;
    final now = _transform.value, from = now.getMaxScaleOnAxis(), moved = now.getTranslation();
    final to = (from * factor).clamp(1.0, ZoomableImage.maxScale), k = to / from;
    if (to < 1.001) return _zoomTo(Matrix4.identity());
    final middle = widget.room.deflateRect(Offset.zero & viewport).center;
    final target = Matrix4.diagonal3Values(to, to, 1)
      ..setTranslationRaw(middle.dx - (middle.dx - moved.x) * k, middle.dy - (middle.dy - moved.y) * k, 0);
    _zoomTo(clampedTransform(target, content, viewport, widget.room));
  }

  void _doubleTapped() {
    final content = _contentRect;
    if (content == null) return;
    if (_transform.value.getMaxScaleOnAxis() > 1.001) return _zoomTo(Matrix4.identity());
    const k = ZoomableImage.tapScale;
    final around = Matrix4.diagonal3Values(k, k, 1)
      ..setTranslationRaw(_tapAt.dx * (1 - k), _tapAt.dy * (1 - k), 0);
    _zoomTo(clampedTransform(around, content, _viewport!, widget.room));
  }

  void _fitAgain(Size viewport) {
    _viewport = viewport;
    _room = widget.room;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _zoom.stop();
      _transform.value = Matrix4.identity();
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      if (viewport != _viewport || widget.room != _room) _fitAgain(viewport);
      final child = KeyedSubtree(key: _content, child: widget.child);
      return Semantics(
        image: true,
        label: widget.label,
        child: GestureDetector(
          key: const Key('zoomable-image'),
          onTap: widget.onTap,
          onDoubleTapDown: (details) => _tapAt = details.localPosition,
          onDoubleTap: _doubleTapped,
          child: InteractiveViewer(
            transformationController: _transform,
            maxScale: ZoomableImage.maxScale,
            // The edges are kept by `clampedTransform`, as Photos keeps them.
            boundaryMargin: const EdgeInsets.all(double.infinity),
            onInteractionStart: (_) => _zoom.stop(),
            child: SizedBox.fromSize(
              size: viewport,
              child: Padding(
                padding: widget.room,
                child: widget.fill ? FittedBox(child: child) : Center(child: child),
              ),
            ),
          ),
        ),
      );
    },
  );
}
