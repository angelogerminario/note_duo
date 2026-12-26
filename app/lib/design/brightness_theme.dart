import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme_choice.dart';

/// [child] in the app's theme as it is in [brightness] (the Appearance options' colours, the
/// same sizes and type): a paper canvas's dark page in a light app, or a white one in a dark
/// app (CANVAS.md §4 "Paper"), shows its cards, ink and editors in its own colours.
class BrightnessTheme extends ConsumerWidget {
  const BrightnessTheme({super.key, required this.brightness, required this.child});

  final Brightness brightness;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.theme;
    // Always a theme, so a change of brightness keeps the widgets under it (it fades over).
    final data = theme.colors.brightness == brightness
        ? theme
        : appTheme(
            ref.watch(appearanceProvider),
            brightness,
            defaultTargetPlatform,
            doc: ref.watch(themeDocProvider),
          );
    return FBasicTheme(
      data: data,
      child: IconTheme.merge(
        data: IconThemeData(color: data.colors.foreground),
        child: child,
      ),
    );
  }
}
