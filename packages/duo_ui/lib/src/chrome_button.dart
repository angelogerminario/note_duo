import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'phone_bar.dart' show PhoneBar;
import 'top_band.dart';
import 'touch.dart';

/// An icon button of the app's chrome (the page header, the sidebar's and panels' headers):
/// forui's small ghost icon button, a header's action. Off without [onPress].
class ChromeButton extends StatelessWidget {
  const ChromeButton({
    super.key,
    required this.icon,
    required this.onPress,
    this.onLongPress,
    this.onSecondaryPress,
    required this.semanticsLabel,
    this.large = false,
    this.size,
  });

  final IconData icon;
  final VoidCallback? onPress;

  /// A long press (touch) and a right click: a menu of more (the history's pages).
  final VoidCallback? onLongPress, onSecondaryPress;

  /// What it is called: read aloud, and shown under a pointer.
  final String semanticsLabel;

  /// The phone bar's: forui's medium size at the bar's 44 points with its 22-point icons
  /// (whatever the Size option: `PhoneBar.button`, `PhoneBar.iconSize`).
  final bool large;

  /// A phone's top band's button at this many points ([TopBand.rowButton]), its icon growing
  /// with it; over [large].
  final double? size;

  @override
  Widget build(BuildContext context) {
    final size = this.size;
    final button = FButton.icon(
      variant: .ghost,
      size: large || size != null ? .md : .sm,
      style: size != null ? TopBand.buttonStyle(size) : (large ? PhoneBar.buttonStyle : const .context()),
      onPress: onPress,
      onLongPress: onLongPress,
      onSecondaryPress: onSecondaryPress,
      semanticsLabel: semanticsLabel,
      child: Icon(icon, size: size != null ? TopBand.iconFor(size) : (large ? PhoneBar.iconSize : null)),
    );
    if (context.isTouch) return button;
    return FTooltip(longPress: false, tipBuilder: (context, _) => Text(semanticsLabel), child: button);
  }
}
