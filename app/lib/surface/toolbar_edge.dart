import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../services/device_preferences.dart';

/// The edge of the page the drawing toolbar is on (any edge, on every device; dragged there or picked
/// in Toolbar Position; kept on this device, a phone's apart: `ToolbarStand`).
enum ToolbarEdge {
  bottom('Bottom', FLucideIcons.panelBottom, Alignment.bottomCenter),
  top('Top', FLucideIcons.panelTop, Alignment.topCenter),
  left('Left', FLucideIcons.panelLeft, Alignment.centerLeft),
  right('Right', FLucideIcons.panelRight, Alignment.centerRight);

  const ToolbarEdge(this.label, this.icon, this.alignment);

  final String label;
  final IconData icon;

  /// Where on the board the bar sits, and where its panel and pages bloom from.
  final Alignment alignment;

  /// The edge named [name]; the bottom when none is chosen.
  static ToolbarEdge of(String? name) => values.asNameMap()[name] ?? bottom;

  /// The one chosen for a wide window.
  static const preference = Preference<ToolbarEdge>('canvas.toolbarEdge', _saved, encode: Saved.name);

  /// The one chosen for a phone, the folded Duo too; null: the bar's own place there (internal 1976).
  static const phonePreference = Preference<ToolbarEdge?>(
    'canvas.phoneToolbarEdge',
    _savedPhone,
    encode: _name,
  );

  static ToolbarEdge? _savedPhone(Object? name) => values.asNameMap()[Saved.text(name)];
  static String? _name(ToolbarEdge? edge) => edge?.name;

  static ToolbarEdge _saved(Object? name) => of(Saved.text(name));

  /// Across at the top and the bottom, upright on the sides.
  Axis get axis => this == bottom || this == top ? Axis.horizontal : Axis.vertical;

  /// The way into the board: where the bar's panel and menus open (beside an upright bar).
  AxisDirection get inward => switch (this) {
    bottom => AxisDirection.up,
    top => AxisDirection.down,
    left => AxisDirection.right,
    right => AxisDirection.left,
  };
}

/// How far [point] is from [edge] of a board of [size].
double edgeDistance(ToolbarEdge edge, Offset point, Size size) => switch (edge) {
  ToolbarEdge.bottom => size.height - point.dy,
  ToolbarEdge.top => point.dy,
  ToolbarEdge.left => point.dx,
  ToolbarEdge.right => size.width - point.dx,
};

/// The edge of a board of [size] nearest [point] (the bottom of equals, then the top).
ToolbarEdge nearestEdge(Offset point, Size size) {
  final distances = {for (final edge in ToolbarEdge.values) edge: edgeDistance(edge, point, size)};
  var best = ToolbarEdge.bottom;
  for (final MapEntry(:key, :value) in distances.entries) {
    if (value < distances[best]!) best = key;
  }
  return best;
}

/// The middle of a bar on [edge] of [room] (the board less its margins): in the middle along
/// the edge, its thickness ([ToolbarMetrics.height]) in from it.
Offset dockedCenter(ToolbarEdge edge, Rect room) {
  const half = ToolbarMetrics.height / 2;
  return switch (edge) {
    ToolbarEdge.bottom => Offset(room.center.dx, room.bottom - half),
    ToolbarEdge.top => Offset(room.center.dx, room.top + half),
    ToolbarEdge.left => Offset(room.left + half, room.center.dy),
    ToolbarEdge.right => Offset(room.right - half, room.center.dy),
  };
}
