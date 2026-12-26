import 'package:flutter/widgets.dart';

// A tab's look: every tab is a folder tinted with the accent on the plain row, its top
// corners rounded and its feet curving out into the row's bottom line; the open one is a
// stronger tint edged in the accent, flowing through the line into the bar under it. A
// pointer over a tab deepens its tint a little.

/// How a tab is drawn in its slot.
@immutable
class TabShape {
  const TabShape({this.top = 6, this.radius = 10, this.foot = 8, this.round = 1});

  /// The room above the tab, in the row.
  final double top;

  /// The rounding of its top corners.
  final double radius;

  /// How far each foot curves out at the bottom, inside the tab's slot (the slot is the tab's
  /// width plus a foot each side, so neighbours never overlap).
  final double foot;

  /// The theme's roundness (Appearance › Corners, internal 1041): [radius] times it, the feet
  /// curving as much as at 1 and less below, square corners and feet at 0.
  final double round;

  /// This shape at the theme's [round]ness.
  TabShape rounded(double round) => TabShape(top: top, radius: radius, foot: foot, round: round);

  @override
  bool operator ==(Object other) =>
      other is TabShape &&
      other.top == top &&
      other.radius == radius &&
      other.foot == foot &&
      other.round == round;

  @override
  int get hashCode => Object.hash(top, radius, foot, round);

  /// The folder's outline in a slot of [size]: up from the left foot, over the rounded top,
  /// down to the right foot; [closed] adds the bottom (to fill it).
  Path outline(Size size, {bool closed = true}) {
    final w = size.width, h = size.height, f = foot, t = top;
    final curve = f * round.clamp(0.0, 1.0);
    final r = (radius * round).clamp(0.0, (w - 2 * f) / 2).clamp(0.0, h - t - curve);
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(f - curve, h)
      ..quadraticBezierTo(f, h, f, h - curve)
      ..lineTo(f, t + r)
      ..arcToPoint(Offset(f + r, t), radius: Radius.circular(r))
      ..lineTo(w - f - r, t)
      ..arcToPoint(Offset(w - f, t + r), radius: Radius.circular(r))
      ..lineTo(w - f, h - curve)
      ..quadraticBezierTo(w - f, h, w - f + curve, h)
      ..lineTo(w, h);
    if (closed) path.close();
    return path;
  }
}

/// Paints a tab: its folder in [rest] (behind the row's bottom line, which stays drawn), or
/// at [lift] 1 the open folder in [fill] edged with [edge], over the line and open into the
/// bar under it; [hover] a pointer over a closed tab.
class TabPainter extends CustomPainter {
  const TabPainter({
    required this.shape,
    required this.lift,
    required this.hover,
    required this.fill,
    required this.rest,
    required this.edge,
  });

  final TabShape shape;
  final double lift, hover;
  final Color fill, rest, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final t = lift + (1 - lift) * hover * 0.35;
    // A closed tab stops above the row's 1 px bottom line; the open one covers it.
    final folder = Size(size.width, size.height - (1 - lift));
    canvas.drawPath(shape.outline(folder), Paint()..color = Color.lerp(rest, fill, t)!);
    if (lift <= 0) return;
    canvas.drawPath(
      // Its feet on the middle of the row's bottom line.
      shape.outline(Size(size.width, size.height - 0.5), closed: false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = edge.withValues(alpha: edge.a * lift),
    );
  }

  @override
  bool shouldRepaint(TabPainter old) =>
      old.lift != lift ||
      old.hover != hover ||
      old.fill != fill ||
      old.rest != rest ||
      old.edge != edge ||
      old.shape != shape;
}
