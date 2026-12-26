import 'package:flutter/widgets.dart';

/// A widget kept until what it is made from changes. Flutter builds nothing below a widget that is
/// the same object as before, so a parent building again (another screen picked, a side sliding)
/// leaves it alone; what it reads from its context (the theme, the window) still reaches it.
///
/// Held by a State, one per place; it keeps the last widget only.
final class MadeOnce {
  Object? _from;
  Widget? _widget;

  /// The widget made from [from] (a record of everything [make] uses, compared with `==`).
  Widget call(Object from, Widget Function() make) {
    if (_widget == null || from != _from) {
      _from = from;
      _widget = make();
    }
    return _widget!;
  }
}
