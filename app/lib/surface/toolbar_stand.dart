import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/device_preferences.dart';
import 'toolbar_edge.dart';

/// Where the drawing toolbar of a canvas or a PDF stands in this window. A wide window and a phone
/// each keep their own edge on this device (internal 1976). A phone's is the bottom until another is
/// picked, the folded Duo's the camera's side.
@immutable
final class ToolbarStand {
  const ToolbarStand(this.edge, this.phone);

  /// For this window; the widget is built again when the edge changes.
  factory ToolbarStand.of(BuildContext context, WidgetRef ref) {
    final phone = PhoneToolbarPlace.of(context);
    if (phone == null) return ToolbarStand(ref.watch(ToolbarEdge.preference.provider), null);
    return ToolbarStand(ref.watch(ToolbarEdge.phonePreference.provider) ?? _own(phone), phone);
  }

  final ToolbarEdge edge;

  /// The place a phone's bars have by themselves; null in a wide window.
  final PhoneToolbarPlace? phone;

  bool get isPhone => phone != null;

  static ToolbarEdge _own(PhoneToolbarPlace phone) => switch (phone) {
    PhoneToolbarPlace.bottom => ToolbarEdge.bottom,
    PhoneToolbarPlace.left => ToolbarEdge.left,
    PhoneToolbarPlace.right => ToolbarEdge.right,
  };

  /// Whether a bar on [edge] is in the strip beside the folded Duo's camera. It stands at the strip's
  /// foot, under the status column.
  bool inStrip(ToolbarEdge edge) => (phone?.upright ?? false) && edge == _own(phone!);

  /// Keeps [edge] for windows like this one. The camera's side is kept as none picked: the bar stays
  /// beside the camera when the phone is turned round.
  void keep(WidgetRef ref, ToolbarEdge edge) {
    final choices = ref.read(devicePreferencesProvider.notifier);
    unawaited(
      isPhone
          ? choices.set(ToolbarEdge.phonePreference, inStrip(edge) ? null : edge)
          : choices.set(ToolbarEdge.preference, edge),
    );
  }

  /// A phone's free room for a bar on [edge], from the page's sides: under the page's top, as low as a
  /// phone's bars go, clear of the camera's strip at the top and on the other side.
  EdgeInsets phoneInsets(BuildContext context, ToolbarEdge edge) {
    const margin = PhoneBar.margin;
    final sides = MediaQuery.viewPaddingOf(context),
        strip = inStrip(edge),
        across = edge == ToolbarEdge.bottom;
    final own = strip ? phone!.sideInset(context) : margin;
    return EdgeInsets.fromLTRB(
      strip || across ? own : margin + sides.left,
      MediaQuery.paddingOf(context).top + margin,
      strip || across ? own : margin + sides.right,
      PhoneToolbarPlace.lowInset(context),
    );
  }

  /// What a phone's bar takes of the page at its edge, a gap with it, past the page's top and the home
  /// indicator's room.
  EdgeInsets phoneRoom(BuildContext context) {
    const bar = ToolbarMetrics.height;
    final insets = phoneInsets(context, edge);
    return switch (edge) {
      ToolbarEdge.bottom => const EdgeInsets.only(bottom: bar + 16),
      ToolbarEdge.top => const EdgeInsets.only(top: PhoneBar.margin + bar),
      ToolbarEdge.left => EdgeInsets.only(left: 2 * insets.left + bar),
      ToolbarEdge.right => EdgeInsets.only(right: 2 * insets.right + bar),
    };
  }

  @override
  bool operator ==(Object other) => other is ToolbarStand && other.edge == edge && other.phone == phone;

  @override
  int get hashCode => Object.hash(edge, phone);
}
