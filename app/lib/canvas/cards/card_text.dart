import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../editor/editor.dart';
import 'card_overflow.dart';

/// Markdown from the top of a card on [color]; text that doesn't fit fades into [color] at the
/// card's foot. [overflow] hears how tall card [id] would be to show it all, when that is more than
/// its own [room] (its height in the file, however tall it is shown).
class CardText extends StatelessWidget {
  const CardText(this.text, {super.key, required this.color, this.id = '', this.overflow, this.room});

  final String text;
  final Color color;
  final String id;
  final CardOverflow? overflow;
  final double? room;

  static const _padding = 8.0;

  @override
  Widget build(BuildContext context) => _Fading(
    color: color,
    id: id,
    overflow: overflow,
    room: room,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: _padding),
      child: NoteBlocksView(text: text),
    ),
  );
}

class _Fading extends SingleChildRenderObjectWidget {
  const _Fading({
    required this.color,
    required this.id,
    required this.overflow,
    required this.room,
    super.child,
  });

  final Color color;
  final String id;
  final CardOverflow? overflow;
  final double? room;

  @override
  RenderCardText createRenderObject(BuildContext context) => RenderCardText(color, id, overflow, room);

  @override
  void updateRenderObject(BuildContext context, RenderCardText renderObject) => renderObject
    ..color = color
    ..report(id, overflow, room);
}

/// Lays its child out as tall as it wants from the top of its own box, cut off at the box and
/// faded there when it is taller.
class RenderCardText extends RenderProxyBox {
  RenderCardText(this._color, this._id, this._overflow, this._room);

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  String _id;
  CardOverflow? _overflow;
  double? _room;
  void report(String id, CardOverflow? overflow, double? room) {
    if (id == _id && overflow == _overflow && room == _room) return;
    _id = id;
    _overflow = overflow;
    _room = room;
    markNeedsLayout();
  }

  /// Whether text (not only the margin under it) is cut off.
  bool get isCut => _cut;
  bool _cut = false;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;
    child.layout(BoxConstraints.tightFor(width: size.width), parentUsesSize: true);
    final tall = child.size.height;
    bool over(double height) => tall - CardText._padding > height + 1;
    _cut = over(size.height);
    _overflow?.tell(_id, over(_room ?? size.height) ? tall.ceilToDouble() : null);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
    if (!_cut) return;
    final fade = math.min(40.0, size.height / 3);
    final foot = Rect.fromLTWH(offset.dx, offset.dy + size.height - fade, size.width, fade);
    context.canvas.drawRect(
      foot,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_color.withValues(alpha: 0), _color.withValues(alpha: 0.8), _color],
          stops: const [0, 0.55, 1],
        ).createShader(foot),
    );
  }
}
