import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'screen_page.dart' show ScreenPage;
import 'text_styles.dart';
import 'tokens.dart';
import 'top_band.dart';
import 'window_caption.dart';

/// What the shell puts in a screen's header (To-do's, Calendar's): the sidebar's button before
/// the title, or on a phone ([phone]) on the bar under the page ([ScreenPage]).
class ScreenChrome extends InheritedWidget {
  const ScreenChrome({
    super.key,
    this.leading,
    this.atEdge,
    this.sidebarBeside = false,
    this.phone = false,
    required super.child,
  });

  final Widget? leading;

  /// Slides a header's start over [leading] while the sidebar comes or goes; `given`: what it gives back,
  /// beside [leading]'s own width, once [leading] has gone.
  final Widget Function({required double given, required Widget child})? atEdge;

  /// A phone's layout: the screen's title large, its bar at the bottom.
  final bool phone;

  /// Whether the screen's sidebar is beside the page (a regular window, its column shown): the
  /// page then leaves out what the sidebar shows (To-do's lists).
  final bool sidebarBeside;

  static ScreenChrome? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScreenChrome>();

  @override
  bool updateShouldNotify(ScreenChrome oldWidget) =>
      oldWidget.leading != leading || oldWidget.sidebarBeside != sidebarBeside || oldWidget.phone != phone;
}

/// A screen's top row: the shell's button ([ScreenChrome]), the title and a line under it, the
/// [actions] (ghost icon buttons, [HeaderButton]), in the safe area. On a desktop it sits in the
/// window's top band, clear of the window's buttons where they reach over it ([CaptionRoom]). On a
/// phone the title is large and the shell's button is on the bar ([ScreenPage]); the row is the
/// phone's top band ([TopBand]).
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.heading, this.subtitle, this.actions = const []});

  /// Empty: none here, the page has its own (To-do's, over its list).
  final String title;

  /// Shown in place of [title]'s words (the calendar's month, changing as it does).
  final Widget? heading;
  final String? subtitle;
  final List<Widget> actions;

  /// The title's look, the same on every screen.
  static TextStyle titleStyle(BuildContext context) => context.text.title.bold.copyWith(height: 1.15);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final room = CaptionRoom.maybeOf(context);
    final chrome = ScreenChrome.maybeOf(context);
    final phone = chrome?.phone ?? false;
    final leading = phone ? null : chrome?.leading;
    final title = Column(
      key: const Key('screen-title'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading ?? Text(this.title, style: titleStyle(context), maxLines: 1, overflow: TextOverflow.ellipsis),
        if (subtitle case final s?)
          Text(s, style: context.text.mutedSm, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
    if (phone) {
      // The title starts where a note's name does, the last button is where a note's ⋯ is.
      return Padding(
        padding: TopBand.paddingOf(context),
        child: ConstrainedBox(
          key: const Key('screen-band'),
          constraints: BoxConstraints(minHeight: TopBand.rowHeightOf(context)),
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: tokens.pageStart, end: tokens.gap / 2),
            child: Row(
              spacing: tokens.gap / 2,
              children: [
                Expanded(child: title),
                ...actions,
              ],
            ),
          ),
        ),
      );
    }
    final from = math.max(leading == null ? tokens.padding : tokens.gap, room?.leading ?? 0);
    Widget atEdge(Widget child) =>
        chrome?.atEdge?.call(given: leading != null ? 2 * tokens.gap - tokens.padding : 0, child: child) ??
        child;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          from,
          tokens.gap,
          math.max(tokens.gap, room?.trailing ?? 0),
          tokens.gap,
        ),
        child: Row(
          spacing: tokens.gap,
          children: [
            Expanded(
              child: atEdge(
                Row(
                  spacing: tokens.gap,
                  children: [
                    ?leading,
                    if (this.title.isEmpty) const Spacer() else Expanded(child: title),
                  ],
                ),
              ),
            ),
            if (actions.isNotEmpty)
              Row(mainAxisSize: MainAxisSize.min, spacing: tokens.gap, children: actions),
          ],
        ),
      ),
    );
  }
}

/// A screen header's icon button, its name as the tooltip; on a phone the top band's size
/// ([TopBand.rowButton]).
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.icon, required this.label, required this.onPress});

  final IconData icon;
  final String label;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final phone = ScreenChrome.maybeOf(context)?.phone ?? false;
    return FTooltip(
      longPress: false,
      tipBuilder: (context, _) => Text(label),
      child: FButton.icon(
        variant: .ghost,
        style: phone ? TopBand.buttonStyle(TopBand.rowButton) : const .context(),
        semanticsLabel: label,
        onPress: onPress,
        child: Icon(icon, size: phone ? TopBand.iconFor(TopBand.rowButton) : null),
      ),
    );
  }
}
