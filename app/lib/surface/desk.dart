import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// What a paper canvas's pages, a PDF's and a picture lie on: grey in light mode, the app's
/// background in dark mode.
Color deskColor(FColors colors) => colors.brightness == Brightness.light ? colors.muted : colors.background;

/// The soft shadow of a page or a picture on the desk; none in dark mode.
BoxShadow sheetShadow(FColors colors) => BoxShadow(
  color: colors.foreground.withValues(alpha: colors.brightness == Brightness.light ? 0.14 : 0),
  blurRadius: 10,
  offset: const Offset(0, 2),
);
