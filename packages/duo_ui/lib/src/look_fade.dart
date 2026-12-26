import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'motion.dart';

/// The app, whose colours fade over to the new ones when its [look] changes (a theme, light and dark, an
/// accent): a picture of the last frame lies over it and fades away. The app itself is built once, in the
/// new look, and takes taps at once. A change while one fades (a colour dragged, a list of themes gone
/// through) is just there under it. With Reduce Motion the look just changes.
class LookFade extends StatefulWidget {
  const LookFade({super.key, required this.look, required this.child});

  /// What tells one look from another (`==`).
  final Object look;
  final Widget child;

  @override
  State<LookFade> createState() => _LookFadeState();
}

class _LookFadeState extends State<LookFade> with SingleTickerProviderStateMixin {
  final _app = GlobalKey();
  final _last = ValueNotifier<ui.Image?>(null);
  late final _fade = AnimationController(vsync: this, duration: Motion.screen, value: 1)
    ..addStatusListener((status) {
      if (status.isCompleted) _drop();
    });

  void _drop() {
    final last = _last.value;
    _last.value = null;
    last?.dispose();
  }

  @override
  void didUpdateWidget(LookFade old) {
    super.didUpdateWidget(old);
    if (old.look == widget.look || _last.value != null || context.reduceMotion) return;
    final app = _app.currentContext?.findRenderObject();
    if (app is! _RenderPictured) return;
    final last = app.picture(MediaQuery.maybeDevicePixelRatioOf(context) ?? 1);
    if (last == null) return;
    _last.value = last;
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _drop();
    _last.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _LastLook(_last, _fade),
    child: _Pictured(key: _app, child: widget.child),
  );
}

class _LastLook extends CustomPainter {
  _LastLook(this.last, this.fade) : super(repaint: Listenable.merge([last, fade]));

  final ValueNotifier<ui.Image?> last;
  final Animation<double> fade;

  @override
  void paint(Canvas canvas, Size size) {
    final last = this.last.value;
    if (last == null) return;
    canvas.drawImageRect(
      last,
      Offset.zero & Size(last.width.toDouble(), last.height.toDouble()),
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(0, 0, 0, 1 - Curves.easeInOut.transform(fade.value)),
    );
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_LastLook old) => old.last != last || old.fade != fade;
}

/// A layer of its own whose last frame can be had as a picture ([RenderRepaintBoundary] gives none once
/// something in it is to be painted again, and by then it is).
class _Pictured extends SingleChildRenderObjectWidget {
  const _Pictured({super.key, super.child});

  @override
  _RenderPictured createRenderObject(BuildContext context) => _RenderPictured();
}

class _RenderPictured extends RenderProxyBox {
  @override
  bool get isRepaintBoundary => true;

  ui.Image? picture(double ratio) {
    final layer = this.layer;
    if (layer is! OffsetLayer || !hasSize || size.isEmpty) return null;
    return layer.toImageSync(Offset.zero & size, pixelRatio: ratio);
  }
}
