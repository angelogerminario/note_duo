import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'phone_nav.dart';
import 'tokens.dart';
import 'touch.dart';

/// Short notices at the bottom of the window, over the page: what was just done, with a button
/// that undoes it, or only words. forui's toasts, on a phone clear of its bar and the keyboard.
/// They go by themselves, or swiped away. Taken before the work (`Notices.of`) they can be shown after it,
/// when the row or the menu that began it may be gone.
class Notices {
  const Notices._(this._toaster);

  factory Notices.of(BuildContext context) => Notices._(FToaster.of(context));

  final FToasterState _toaster;

  /// How long one with Undo stays: long enough to read it and reach the button.
  static const undoFor = Duration(seconds: 8);
  static const sayFor = Duration(seconds: 5);

  /// [message], and Undo: [onUndo], once. What it returns takes it away early, where the next page
  /// needs its place.
  VoidCallback undo(String message, {required VoidCallback onUndo, IconData? icon, Key? key}) => _show(
    key: key,
    icon: icon,
    message: message,
    duration: undoFor,
    suffix: (entry) => _button(entry, 'Undo', onUndo, const Key('notice-undo')),
  );

  /// [message] and what there is to see about it: [onPress], once, behind a button that says [label].
  VoidCallback offer(
    String message, {
    required String label,
    required VoidCallback onPress,
    IconData? icon,
    Key? key,
  }) => _show(
    key: key,
    icon: icon,
    message: message,
    duration: undoFor,
    suffix: (entry) => _button(entry, label, onPress, const Key('notice-offer')),
  );

  static Widget _button(FToasterEntry entry, String label, VoidCallback onPress, Key key) => FButton(
    key: key,
    variant: .outline,
    size: .sm,
    mainAxisSize: .min,
    onPress: () {
      if (!entry.showing) return;
      entry.dismiss();
      onPress();
    },
    child: Text(label),
  );

  void say(String message, {IconData? icon, Key? key}) =>
      _show(key: key, icon: icon, message: message, duration: sayFor);

  /// [message] and a turning wheel, until what it returns is called: work that takes a while.
  VoidCallback working(String message, {Key? key}) =>
      _show(key: key, icon: null, message: message, duration: null, busy: true);

  VoidCallback _show({
    required Key? key,
    required IconData? icon,
    required String message,
    required Duration? duration,
    bool busy = false,
    Widget Function(FToasterEntry entry)? suffix,
  }) {
    if (!_toaster.mounted) return () {};
    final entry = _toaster.show(
      alignment: _toaster.context.isTouch ? .bottomCenter : .bottomEnd,
      duration: duration,
      builder: (context, entry) => Padding(
        padding: EdgeInsets.only(bottom: _above(_toaster.context)),
        child: Semantics(
          liveRegion: true,
          child: FToast(
            key: key,
            icon: busy ? const FCircularProgress() : (icon == null ? null : Icon(icon)),
            title: Text(message, maxLines: 3, overflow: TextOverflow.ellipsis),
            suffix: suffix?.call(entry),
          ),
        ),
      ),
    );
    return () {
      if (entry.showing) entry.dismiss();
    };
  }

  /// How far above forui's place for it: over a phone's bar and the keyboard.
  static double _above(BuildContext context) {
    final media = MediaQuery.of(context);
    final bar = Breakpoints.isCompact(media.size.width) ? PhoneNav.room(context) - media.padding.bottom : 0.0;
    return math.max(0, math.max(bar, media.viewInsets.bottom - media.padding.bottom));
  }
}
