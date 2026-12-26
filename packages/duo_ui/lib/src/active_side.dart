import 'package:flutter/widgets.dart';

/// Whether the page under it is the focused side of two (the shell puts one round each side;
/// outside one, a page is always active). Only the focused side shows its toolbars: a note's pill,
/// a canvas's bar. An editor in a side that loses the focus lets go of the keyboard, and one that
/// takes the keyboard focuses its side ([activate]).
class ActiveSide extends InheritedWidget {
  const ActiveSide({super.key, required this.active, this.onActivate, required super.child});

  final bool active;

  /// Focuses this side.
  final VoidCallback? onActivate;

  /// Whether [context] is on the focused side (true outside a side).
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ActiveSide>()?.active ?? true;

  /// Focuses the side around [context], if it isn't (without depending on it: from a listener).
  static void activate(BuildContext context) {
    final side = context.getInheritedWidgetOfExactType<ActiveSide>();
    if (side != null && !side.active) side.onActivate?.call();
  }

  @override
  bool updateShouldNotify(ActiveSide oldWidget) => active != oldWidget.active;
}
