import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/window_chrome.dart';

/// The window's buttons where the app draws them (Windows, Linux: their runners hide the
/// title bar): minimize, maximize and close, flush with the window's top corner and as tall
/// as the band, flat as Windows' own (forui's still tappable, no bounce), close turning
/// forui's destructive red under the mouse.
class CaptionButtons extends ConsumerWidget {
  const CaptionButtons({super.key, required this.height});

  final double height;

  /// One button's width: Windows' 46 points.
  static double buttonWidth(BuildContext context) => 46 * context.tokens.scaling;

  static double widthOf(BuildContext context) => 3 * buttonWidth(context);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chrome = ref.watch(windowChromeProvider);
    final colors = context.theme.colors;
    final width = buttonWidth(context);
    Widget button(String key, IconData icon, VoidCallback onPress, {bool close = false}) => FTappable.static(
      key: Key(key),
      onPress: onPress,
      builder: (context, variants, _) {
        final hot =
            variants.contains(FTappableVariant.hovered) || variants.contains(FTappableVariant.pressed);
        return ColoredBox(
          color: !hot ? const Color(0x00000000) : (close ? colors.destructive : colors.muted),
          child: SizedBox(
            width: width,
            height: height,
            child: Icon(
              icon,
              size: 16 * context.tokens.scaling,
              color: close && hot ? colors.destructiveForeground : colors.foreground,
            ),
          ),
        );
      },
    );
    return Row(
      key: const Key('window-buttons'),
      mainAxisSize: MainAxisSize.min,
      children: [
        button('window-minimize', FLucideIcons.minus, chrome.minimize),
        button('window-maximize', FLucideIcons.square, chrome.maximize),
        button('window-close', FLucideIcons.x, chrome.close, close: true),
      ],
    );
  }
}
