import 'dart:math' as math;

import 'package:flutter/widgets.dart';

// Where a menu goes: below its button, centred on it, or above it when it doesn't fit below and
// there is more room above; a context menu beside its point, to its right and below it, flipped to
// the left near the window's right edge and above the point as a button's menu is. Always inside
// the window's safe part, above the keyboard; taller than its room, it scrolls inside.

/// The space between a menu and its button (or its point, both ways).
const menuGap = 4.0;

/// The least height a menu gets, however little room there is.
const menuMinRoom = 96.0;

/// Which side of its anchor a menu took, and the point it blooms from in its own box.
typedef MenuPlace = ({bool above, bool leftward, Alignment origin});

/// How a button's menu lines up with its anchor across: centred on it, or its start or end
/// edge on the anchor's (a bar's menus, `MenuOverBar`).
enum MenuAlign { center, start, end }

/// The room for a menu above and below [anchor] (a button's box, or an empty rect at a
/// context menu's point) inside [bounds].
({double above, double below}) menuRooms(Rect anchor, Rect bounds) =>
    (above: anchor.top - menuGap - bounds.top, below: bounds.bottom - anchor.bottom - menuGap);

/// The side a menu of [size] takes (measured with the larger room): below if it fits there,
/// else the side with more room; to a point's left only when it doesn't fit on its right and
/// the left has more room.
MenuPlace placeMenu(
  Rect anchor,
  Size size,
  Rect bounds, {
  required bool atPoint,
  MenuAlign align = MenuAlign.center,
}) {
  final rooms = menuRooms(anchor, bounds);
  final above = size.height > rooms.below && rooms.above > rooms.below;
  final leftward =
      atPoint &&
      anchor.left + menuGap + size.width > bounds.right &&
      anchor.left - bounds.left > bounds.right - anchor.left;
  final rect = menuRect(
    anchor,
    size,
    bounds,
    atPoint: atPoint,
    above: above,
    leftward: leftward,
    align: align,
  );
  final across = switch (align) {
    MenuAlign.center => anchor.center.dx,
    // Near the end it is lined up with, where its button is.
    MenuAlign.start => anchor.left + rect.width * 0.05,
    MenuAlign.end => anchor.right - rect.width * 0.05,
  };
  final from = atPoint ? anchor.center : Offset(across, above ? anchor.top : anchor.bottom);
  final x = rect.width <= 0 ? 0.0 : ((from.dx - rect.left) / rect.width * 2 - 1).clamp(-1.0, 1.0);
  return (above: above, leftward: leftward, origin: Alignment(x, above ? 1 : -1));
}

/// A menu of [size]'s box on its side of [anchor], kept inside [bounds].
Rect menuRect(
  Rect anchor,
  Size size,
  Rect bounds, {
  required bool atPoint,
  required bool above,
  required bool leftward,
  MenuAlign align = MenuAlign.center,
}) {
  final x = !atPoint
      ? switch (align) {
          MenuAlign.center => anchor.center.dx - size.width / 2,
          MenuAlign.start => anchor.left,
          MenuAlign.end => anchor.right - size.width,
        }
      : leftward
      ? anchor.left - menuGap - size.width
      : anchor.left + menuGap;
  final y = above ? anchor.top - menuGap - size.height : anchor.bottom + menuGap;
  return Rect.fromLTWH(
    x.clamp(bounds.left, math.max(bounds.left, bounds.right - size.width)),
    y.clamp(bounds.top, math.max(bounds.top, bounds.bottom - size.height)),
    size.width,
    size.height,
  );
}

/// Lays a menu out on its side of [anchor] at every size it takes (a submenu's page is
/// taller or wider): the edge by the anchor stays put.
class MenuLayout extends SingleChildLayoutDelegate {
  MenuLayout({
    required this.anchor,
    required this.bounds,
    required this.room,
    required this.atPoint,
    required this.above,
    required this.leftward,
    this.align = MenuAlign.center,
  });

  final Rect anchor, bounds;
  final double room;
  final bool atPoint, above, leftward;
  final MenuAlign align;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.max(0, bounds.width), maxHeight: room);

  @override
  Offset getPositionForChild(Size size, Size childSize) => menuRect(
    anchor,
    childSize,
    bounds,
    atPoint: atPoint,
    above: above,
    leftward: leftward,
    align: align,
  ).topLeft;

  @override
  bool shouldRelayout(MenuLayout old) =>
      anchor != old.anchor ||
      bounds != old.bounds ||
      room != old.room ||
      atPoint != old.atPoint ||
      above != old.above ||
      leftward != old.leftward ||
      align != old.align;
}
