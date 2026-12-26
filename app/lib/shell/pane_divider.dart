import 'dart:async';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The line between the two sides of the page: the sidebars' 1 px rule with their grip in its
/// middle ([ResizeThumb]).
/// A drag on the line or the grip moves it ([onDrag], the left side's
/// new width from the pointer's x in the split), [onEnd] when it lets go; a double tap on the
/// grip ([onReset]) shares the page evenly again. The grip springs bigger while a pointer is
/// on the line or a drag holds it, as the sidebars' does. Laid out over the split, its
/// [left] being the line's x (a stack as big as the split, which only its line and grip hit).
class PaneDivider extends StatefulWidget {
  const PaneDivider({
    super.key,
    required this.left,
    required this.onDrag,
    required this.onEnd,
    required this.onReset,
  });

  final double left;
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  final VoidCallback onReset;

  /// How far the line's drag area reaches into each side.
  static const _grab = 4.0;

  @override
  State<PaneDivider> createState() => _PaneDividerState();
}

class _PaneDividerState extends State<PaneDivider> {
  final _engaged = <Object>{};
  final _grip = ValueNotifier(false);

  /// The pointer's x in the split when a drag began, less the line's.
  double? _offset;

  void _engage(Object who, bool on) {
    on ? _engaged.add(who) : _engaged.remove(who);
    scheduleMicrotask(() {
      if (mounted) _grip.value = _engaged.isNotEmpty;
    });
  }

  @override
  void dispose() {
    _grip.dispose();
    super.dispose();
  }

  /// [global]'s x in the split (the divider's stack covers it).
  double _x(Offset global) => (context.findRenderObject()! as RenderBox).globalToLocal(global).dx;

  Widget _area(String name, {Widget? child, bool resets = false}) {
    final hover = (name, 'hover'), held = (name, 'held');
    void end() {
      _engage(held, false);
      if (_offset != null) {
        _offset = null;
        widget.onEnd();
      }
    }

    return MouseRegion(
      key: ValueKey('pane-divider-$name'),
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => _engage(hover, true),
      onExit: (_) => _engage(hover, false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragDown: (_) => _engage(held, true),
        onHorizontalDragStart: (d) => _offset = _x(d.globalPosition) - widget.left,
        onHorizontalDragUpdate: (d) {
          if (_offset case final offset?) widget.onDrag(_x(d.globalPosition) - offset);
        },
        onHorizontalDragEnd: (_) => end(),
        onHorizontalDragCancel: end,
        onDoubleTap: resets ? widget.onReset : null,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final thumb = ResizeThumb.hitSizeOf(context);
    return Stack(
      key: const Key('pane-divider'),
      children: [
        Positioned(left: widget.left, top: 0, bottom: 0, width: 1, child: const Rule(vertical: true)),
        Positioned(
          left: widget.left - PaneDivider._grab,
          top: 0,
          bottom: 0,
          width: 2 * PaneDivider._grab + 1,
          child: _area('line'),
        ),
        Positioned(
          left: widget.left + 0.5 - thumb.width / 2,
          top: 0,
          bottom: 0,
          width: thumb.width,
          child: Center(
            child: _area(
              'grip',
              resets: true,
              child: ValueListenableBuilder(
                valueListenable: _grip,
                builder: (context, active, _) => ResizeThumb(active: active),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
