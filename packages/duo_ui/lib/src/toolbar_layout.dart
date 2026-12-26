import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A toolbar row longer than its room (the ＋ page): it scrolls sideways, its ends fading
/// where more buttons are, as iOS's scrolling bars do.
class ToolbarScroll extends StatefulWidget {
  const ToolbarScroll({super.key, required this.child});

  final Widget child;

  /// How far in from an end the buttons fade.
  static const fade = 24.0;

  @override
  State<ToolbarScroll> createState() => _ToolbarScrollState();
}

class _ToolbarScrollState extends State<ToolbarScroll> {
  final _controller = ScrollController();
  var _before = false, _after = true; // more buttons off the start, off the end

  bool _metrics(ScrollMetrics m) {
    final before = m.pixels > m.minScrollExtent + 0.5;
    final after = m.pixels < m.maxScrollExtent - 0.5;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // A mask's alpha, not a colour: where the buttons show and where they fade out.
  static const _shown = Color(0xFFFFFFFF), _gone = Color(0x00FFFFFF);

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (n) => _metrics(n.metrics),
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => _metrics(n.metrics),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          final stop = (ToolbarScroll.fade / bounds.width).clamp(0.0, 0.5);
          return LinearGradient(
            colors: [_before ? _gone : _shown, _shown, _shown, _after ? _gone : _shown],
            stops: [0, stop, 1 - stop, 1],
          ).createShader(bounds);
        },
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// Where the editor's toolbar floats in a wide window: the middle of this, over the
/// keyboard. A canvas board is one, so a card being edited gets the pill in the board's
/// middle, not inside the card; a note without one uses its own box.
class ToolbarArea extends SingleChildRenderObjectWidget {
  const ToolbarArea({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderToolbarArea();

  /// The nearest area around [context] on screen; null outside one.
  static Rect? of(BuildContext context) {
    final box = context.findAncestorRenderObjectOfType<_RenderToolbarArea>();
    if (box == null || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
  }
}

class _RenderToolbarArea extends RenderProxyBox {}
