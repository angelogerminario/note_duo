import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether a plain tap on a link opens it on the other half of the unfolded iPhone Duo. The one
/// switch: false, and a tap there opens in place as it does everywhere else; Open Beside stays in
/// a held link's menu.
const unfoldedDuoTapsBeside = true;

/// Whether the page has room for two sides now, and whether a tap on a link opens it beside
/// (`tapsBeside`: the unfolded Duo). The page says so as it lays out (`PaneSplit`).
typedef TwoSides = ({bool room, bool tapsBeside});

final twoSidesProvider = NotifierProvider<TwoSidesNotifier, TwoSides>(TwoSidesNotifier.new);

class TwoSidesNotifier extends Notifier<TwoSides> {
  @override
  TwoSides build() => (room: false, tapsBeside: false);

  void set(TwoSides sides) {
    if (state != sides) state = sides;
  }
}

/// A link just opened beside: where it is on the screen now ([link], null once out of view). The
/// page shows the way from it to the other side for a moment (`BesideLine`). Each one is new.
final class BesideLink {
  const BesideLink(this.link);

  final Rect? Function() link;
}

final besideLinkProvider = NotifierProvider<BesideLinkNotifier, BesideLink?>(BesideLinkNotifier.new);

class BesideLinkNotifier extends Notifier<BesideLink?> {
  @override
  BesideLink? build() => null;

  void show(Rect? Function() link) => state = BesideLink(link);
}
