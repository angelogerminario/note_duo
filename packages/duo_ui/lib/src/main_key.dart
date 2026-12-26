import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether [platform]'s shortcuts are Ctrl's (Windows, Linux) rather than ⌘'s. Android has
/// both: the keys stay ⌘'s there (a keyboard's Meta) and Ctrl's work too ([withCtrlToo]).
bool usesCtrlKeys(TargetPlatform platform) =>
    platform == TargetPlatform.windows || platform == TargetPlatform.linux;

/// [key] with the system's main modifier: ⌘ on Apple's systems, Ctrl on Windows and Linux. The
/// same key is the same object each time (an activator has no equality of its own).
SingleActivator mainKey(
  LogicalKeyboardKey key, {
  bool shift = false,
  bool alt = false,
  TargetPlatform? platform,
}) {
  final ctrl = usesCtrlKeys(platform ?? defaultTargetPlatform);
  return _made[(key, ctrl, shift, alt)] ??= SingleActivator(
    key,
    meta: !ctrl,
    control: ctrl,
    shift: shift,
    alt: alt,
  );
}

final _made = <(LogicalKeyboardKey, bool, bool, bool), SingleActivator>{};

/// [apple] on Apple's systems (and Android), [other] on Windows and Linux: for the keys whose
/// habit differs by more than the modifier (⌘[ and Alt+←).
SingleActivator systemKey(
  SingleActivator apple, {
  required SingleActivator other,
  TargetPlatform? platform,
}) => usesCtrlKeys(platform ?? defaultTargetPlatform) ? other : apple;

/// [bindings], on Android with Ctrl's beside each of ⌘'s: a tablet's keyboard has no ⌘, and the
/// system keeps most of Meta's keys to itself. A Ctrl key already bound stays as it is.
Map<ShortcutActivator, T> withCtrlToo<T>(Map<ShortcutActivator, T> bindings, {TargetPlatform? platform}) {
  if ((platform ?? defaultTargetPlatform) != TargetPlatform.android) return bindings;
  bool bound(SingleActivator k) => bindings.keys.any(
    (o) =>
        o is SingleActivator &&
        o.trigger == k.trigger &&
        o.control == k.control &&
        o.shift == k.shift &&
        o.alt == k.alt &&
        o.meta == k.meta,
  );
  final more = <ShortcutActivator, T>{};
  for (final MapEntry(:key, :value) in bindings.entries) {
    if (key is! SingleActivator || !key.meta || key.control) continue;
    final ctrl = SingleActivator(key.trigger, control: true, shift: key.shift, alt: key.alt);
    if (!bound(ctrl)) more[ctrl] = value;
  }
  return {...bindings, ...more};
}

/// Whether the main modifier is held ([mainKey]'s): a click that opens in a new tab. Android: ⌘ or Ctrl.
bool get isMainKeyPressed {
  final keys = HardwareKeyboard.instance;
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.linux => keys.isControlPressed,
    TargetPlatform.android => keys.isControlPressed || keys.isMetaPressed,
    _ => keys.isMetaPressed,
  };
}
