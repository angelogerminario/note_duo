import 'package:flutter/widgets.dart';

/// The room a wide page's own bars keep at the bottom: the screen's (the home indicator), not the bar of
/// screens' at the left while the sidebar is hidden. They stay where they are as the sidebar comes and goes.
double wideBottom(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom;

/// What the bar of screens there takes of the left, minimized, with a gap.
const barOfScreensRoom = 88.0;

/// Whether the bar of screens floats over the page's bottom left corner.
bool barOverCorner(BuildContext context) => MediaQuery.paddingOf(context).bottom > wideBottom(context);
