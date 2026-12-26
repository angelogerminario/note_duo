import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:forui/forui.dart' show FAdaptiveScope;

/// Whether [platform] is touched rather than pointed at: iOS, Android and Fuchsia, forui's
/// touch platforms.
bool isTouchPlatform(TargetPlatform platform) => switch (platform) {
  TargetPlatform.iOS || TargetPlatform.android || TargetPlatform.fuchsia => true,
  _ => false,
};

extension TouchContext on BuildContext {
  /// Whether the app is touched here (a phone, a tablet), not pointed at: the platform of the
  /// nearest forui theme ([FAdaptiveScope]), which the app or a test can set. Finger-sized
  /// handles, menus that leave the keyboard's focus where it is, long presses for menus.
  bool get isTouch => FAdaptiveScope.of(this).touch;
}
