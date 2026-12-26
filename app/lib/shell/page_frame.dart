import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// A page of the shell. Its [tabs] row, on the frame up to the screen's top, and its
/// [header] rows (the page's bar, in the open tab's tint: `tokens.pageBar`) keep the screen's
/// safe area: the clock and the camera at the top, a notch at the sides. A line in the open
/// tab's edge colour (`tokens.pageEdge`) runs edge to edge under each header row; the tabs
/// draw their own bottom line in it, the open tab flowing through it into the first header
/// row as one sheet. Its [body] (a note's text, a canvas, Home) runs to the screen's edges,
/// the Duo's empty strip on its right too, with only its own margins: the body keeps the
/// bottom of the safe area alone (lists end above the home indicator). The page's
/// [MediaQuery] holds the safe area of the sides where it meets the screen (`AdaptiveShell`).
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, this.tabs, required this.header, required this.body, this.focused = true});

  final Widget? tabs;

  /// The focused side of two (or the only one): its bar in the open tab's tint; the other
  /// side's grey (`tokens.idleTab`, its lines `tokens.idleEdge`).
  final bool focused;
  final List<Widget> header;
  final Widget body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (tabs case final tabs?)
        ColoredBox(
          key: const Key('tab-row'),
          color: context.tokens.sidebarBackground,
          child: SurfaceTheme(ThemeSurface.frame, child: SafeArea(bottom: false, child: tabs)),
        ),
      for (final (i, row) in header.indexed) ...[
        ColoredBox(
          key: i == 0 ? const Key('page-bar') : null,
          color: focused ? context.tokens.pageBar : context.tokens.idleTab,
          child: SurfaceTheme(
            ThemeSurface.bar,
            child: SafeArea(top: i == 0 && tabs == null, bottom: false, child: row),
          ),
        ),
        Rule(color: focused ? context.tokens.pageEdge : context.tokens.idleEdge),
      ],
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeLeft: true,
          removeRight: true,
          child: body,
        ),
      ),
    ],
  );
}
