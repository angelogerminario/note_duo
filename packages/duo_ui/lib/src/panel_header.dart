import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'appear.dart';
import 'panel_title.dart';
import 'round_button.dart';
import 'text_styles.dart';
import 'tokens.dart';

/// A panel header's title, on one line in the middle: the next page's fades in in place of
/// the last's.
class PanelHeaderText extends StatelessWidget {
  const PanelHeaderText(this.title, {super.key, required this.style});

  final String title;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FadeNew(
    child: Text(
      title,
      key: ValueKey(title),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: style,
    ),
  );
}

/// A form's header ([PanelAction]s): [cancel] at the start, [done] in bold at the end, the title
/// between them. Without a [done] the sheet's or the window's × stays ([close]).
class PanelFormBar extends StatelessWidget {
  const PanelFormBar({super.key, required this.title, this.cancel, this.done, this.close});

  final Widget title;
  final PanelAction? cancel, done;
  final Widget? close;

  @override
  Widget build(BuildContext context) => NavigationToolbar(
    middleSpacing: context.tokens.gap / 2,
    leading: switch (cancel) {
      final cancel? => _ActionButton(cancel),
      null => null,
    },
    middle: title,
    trailing: switch (done) {
      final done? => _ActionButton(done, bold: true),
      null => close,
    },
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(this.action, {this.bold = false});

  final PanelAction action;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final press = action.onPress, colors = context.theme.colors;
    final style = bold ? context.text.md.semiBold : context.text.md;
    // As tall as the bar, so its words are never cut and it is easy to hit.
    return Builder(
      builder: (button) => FTappable(
        key: action.key,
        semanticsLabel: action.label,
        behavior: HitTestBehavior.opaque,
        onPress: press == null ? null : () => press(button),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.tokens.gap * 1.5),
          child: Center(
            widthFactor: 1,
            child: ExcludeSemantics(
              child: Text(
                action.label,
                maxLines: 1,
                style: style.copyWith(color: press == null ? colors.mutedForeground : colors.primary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A panel sheet's top row, in place of a small grabber: the page in front's title in the middle,
/// its way back at the start, a big round × at the end. The whole row drags the sheet down (forui's
/// sheet follows a drag anywhere outside its scrolling content).
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.headings});

  final PanelHeadings headings;

  /// The round buttons' diameter (45 on an iPhone).
  static const diameter = 36.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = RoundButton.sizeOf(context, diameter);
    return ListenableBuilder(
      listenable: headings,
      builder: (context, _) {
        final heading = headings.current;
        final padding = EdgeInsets.fromLTRB(tokens.padding, tokens.gap * 1.5, tokens.padding, 0);
        final close = RoundButton(
          key: const Key('sheet-close'),
          icon: FLucideIcons.x,
          semanticsLabel: 'Close',
          diameter: diameter,
          onPress: headings.close,
        );
        if (heading.cancel != null || heading.done != null) {
          // The buttons' own padding reaches into the sheet's.
          return Padding(
            key: const Key('sheet-header'),
            padding: padding.copyWith(left: tokens.gap / 2, right: tokens.gap / 2),
            child: SizedBox(
              height: size,
              child: PanelFormBar(
                title: Semantics(
                  header: true,
                  child: PanelHeaderText(heading.title, style: context.text.lg.semiBold),
                ),
                cancel: heading.cancel,
                done: heading.done,
                close: close,
              ),
            ),
          );
        }
        if (heading.mark case final mark?) {
          return Padding(
            key: const Key('sheet-header'),
            padding: padding,
            child: Row(
              spacing: tokens.gap * 1.25,
              children: [
                Container(
                  width: 4,
                  height: 24,
                  decoration: BoxDecoration(color: mark, borderRadius: BorderRadius.all(tokens.capsule(4))),
                ),
                Expanded(
                  child: Semantics(header: true, child: Text(heading.title, style: context.text.lg.semiBold)),
                ),
                close,
              ],
            ),
          );
        }
        return Padding(
          key: const Key('sheet-header'),
          padding: padding,
          child: SizedBox(
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: size + tokens.gap),
                  child: Semantics(
                    header: true,
                    child: PanelHeaderText(heading.title, style: context.text.lg.semiBold),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FadeNew(
                    child: switch (heading.back) {
                      final back? => RoundButton(
                        key: const Key('panel-back'),
                        icon: FLucideIcons.chevronLeft,
                        semanticsLabel: 'Back',
                        diameter: diameter,
                        onPress: back,
                      ),
                      null => const SizedBox.shrink(),
                    },
                  ),
                ),
                Align(alignment: AlignmentDirectional.centerEnd, child: close),
              ],
            ),
          ),
        );
      },
    );
  }
}
