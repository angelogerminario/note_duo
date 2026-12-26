import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';

/// The way from a link to the note it opened beside: the link lit, and a line from it to the other
/// note's name, drawn once, there for a moment, gone. Nothing with Reduce Motion, nor with one
/// side on the screen. It lies over both sides and takes no touches. The unfolded Duo, where every
/// tap opens beside, only lights the link ([BesideLine.line] false).
class BesideLine extends ConsumerStatefulWidget {
  const BesideLine({super.key, required this.divider, required this.line});

  /// Where the two sides meet, from the left; null with one side.
  final double? divider;
  final bool line;

  @override
  ConsumerState<BesideLine> createState() => _BesideLineState();
}

/// What is drawn: the lit link, and the line's ends.
typedef _Way = ({Rect link, Offset from, Offset to});

class _BesideLineState extends ConsumerState<BesideLine> with SingleTickerProviderStateMixin {
  /// The other note is laid out by then.
  static const _settle = Duration(milliseconds: 80);

  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() => _way = null);
    });
  Timer? _wait;
  _Way? _way;

  @override
  void dispose() {
    _wait?.cancel();
    _time.dispose();
    super.dispose();
  }

  void _show(BesideLink shown) {
    _wait?.cancel();
    _time.stop();
    setState(() => _way = null);
    if (context.reduceMotion) return;
    _wait = Timer(_settle, () {
      final way = _find(shown);
      if (way == null) return;
      setState(() => _way = way);
      unawaited(_time.forward(from: 0));
    });
  }

  _Way? _find(BesideLink shown) {
    final box = context.findRenderObject(), divider = widget.divider, global = shown.link();
    if (box is! RenderBox || !box.hasSize || divider == null || global == null) return null;
    final link = box.globalToLocal(global.topLeft) & global.size;
    final page = Offset.zero & box.size, gap = context.tokens.gap;
    if (!page.contains(link.center)) return null;
    final right = link.center.dx < divider;
    final other = right
        ? Rect.fromLTRB(divider, 0, page.right, page.bottom)
        : Rect.fromLTRB(0, 0, divider, page.bottom);
    final name = _nameIn(other, box);
    final y = name?.center.dy ?? link.top;
    final to = right
        ? Offset(math.max(divider + gap / 2, (name?.left ?? divider) - gap * 0.75), y)
        : Offset(math.min(divider - gap / 2, (name?.right ?? divider) + gap * 0.75), y);
    return (link: link, from: right ? link.topRight : link.topLeft, to: to);
  }

  /// The note's name on the [side], or null where the page has none in view.
  Rect? _nameIn(Rect side, RenderBox box) {
    Rect? found;
    void look(Element e) {
      if (found != null) return;
      final w = e.widget;
      if (w is Offstage && w.offstage) return;
      if (w.key == const Key('note-heading-title')) {
        if (e.findRenderObject() case final RenderBox name when name.attached && name.hasSize) {
          final at = box.globalToLocal(name.localToGlobal(Offset.zero)) & name.size;
          if (side.contains(at.center)) found = at;
        }
        return;
      }
      e.visitChildren(look);
    }

    // The page's sides lie beside this one, in the same stack.
    context.visitAncestorElements((e) {
      if (e.widget is! Stack) return true;
      e.visitChildren(look);
      return false;
    });
    return found;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(besideLinkProvider, (_, shown) {
      if (shown != null) _show(shown);
    });
    final way = _way;
    if (way == null) return const SizedBox.expand();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: const Key('beside-line'),
          size: Size.infinite,
          painter: _WayPainter(
            way,
            _time,
            line: widget.line,
            color: context.theme.colors.primary,
            corner: context.tokens.corner(context.tokens.gap / 2),
          ),
        ),
      ),
    );
  }
}

class _WayPainter extends CustomPainter {
  _WayPainter(this.way, this.time, {required this.line, required this.color, required this.corner})
    : super(repaint: time);

  final _Way way;
  final Animation<double> time;
  final bool line;
  final Color color;
  final Radius corner;

  /// The parts of its time it is drawn in, and leaves from.
  static const _drawn = 0.25, _leaves = 0.75;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final seen = t < _leaves ? 1.0 : 1 - (t - _leaves) / (1 - _leaves);
    final drawn = Motion.ease.transform((t / _drawn).clamp(0.0, 1.0));
    final lit = RRect.fromRectAndRadius(way.link.inflate(2), corner);
    canvas.drawRRect(lit, Paint()..color = color.withValues(alpha: 0.16 * seen * drawn));
    if (!line) return;
    final paint = Paint()..color = color.withValues(alpha: seen);
    final (from, to) = (way.from, way.to);
    canvas.drawCircle(from, 3, paint);
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(
        from.dx + (to.dx - from.dx) * 0.35,
        from.dy + (to.dy - from.dy) * 0.8,
        from.dx + (to.dx - from.dx) * 0.65,
        to.dy,
        to.dx,
        to.dy,
      );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = paint.color;
    for (final part in path.computeMetrics()) {
      canvas.drawPath(part.extractPath(0, part.length * drawn), stroke);
    }
    if (drawn > 0.95) canvas.drawCircle(to, 3, paint);
  }

  @override
  bool shouldRepaint(_WayPainter old) =>
      old.way != way || old.line != line || old.color != color || old.corner != corner;
}
