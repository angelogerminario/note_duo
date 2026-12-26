import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'page_groups.dart';
import 'surface_theme.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';

// A sidebar's list in forui's look (internal FORUI L3, L4) with its rows as slivers: forui's
// `FSidebarGroup` and nesting `FSidebarItem` are Columns, which lay out every row, so the file
// tree of a big vault would be laid out whole (internal DESIGN §9 "forui notes"). The sections here
// draw forui's group header and spacing around a sliver; rows are forui's own `FSidebarItem`
// (no children), indented as forui nests them.

/// The room at the end of a side column's list ([room], then the screen's bottom safe area): the
/// columns reach the bottom of the screen, so the list scrolls under the home indicator and its
/// last row can still come up above it (a band there would cut the list short).
double sideListEnd(BuildContext context, double room) => room + MediaQuery.paddingOf(context).bottom;

/// forui's space between the sidebar's header and its list, and at the list's end.
const sidebarListGap = 8.0;

/// [theme] with a sidebar's sections as groups of a page ([SidebarSection.grouped]: a phone's
/// Home), [edge] points from its sides: their titles start and end there, their rows stand inside
/// the group, taller, for a finger.
FThemeData sidebarInGroups(FThemeData theme, double edge) {
  // One theme for each: made anew at every build, everything under it would build again too.
  if (_inGroups[theme] case (final at, final made) when at == edge) return made;
  final inside = edge / 4;
  final item = theme.sidebarStyle.groupStyle.itemStyle.padding.resolve(TextDirection.ltr);
  final made = theme.copyWith(
    sidebarStyle: .delta(
      groupStyle: .delta(
        padding: .value(EdgeInsets.symmetric(horizontal: inside)),
        headerPadding: .value(EdgeInsets.fromLTRB(edge - inside, 0, edge - inside, 2)),
        childrenSpacing: 0,
        itemStyle: .delta(
          padding: .value(item.copyWith(top: edge * 0.6, bottom: edge * 0.6)),
          // Grey arrows, as Settings' rows have.
          collapsibleIconStyle: .delta([.all(.delta(color: theme.colors.mutedForeground))]),
        ),
      ),
    ),
  );
  _inGroups[theme] = (edge, keepRecipeOf(theme, made));
  return made;
}

final _inGroups = Expando<(double, FThemeData)>('sidebar in a page’s groups');

/// A sidebar's search field over its list, the same in every screen's sidebar (Notes', the
/// Calendar's); the list comes [sidebarListGap] below.
class SidebarSearch extends StatelessWidget {
  const SidebarSearch({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: context.theme.sidebarStyle.groupStyle.padding
        .resolve(Directionality.of(context))
        .copyWith(top: context.tokens.gap, bottom: context.tokens.gap),
    child: child,
  );
}

/// A sidebar section's words in place of its rows (none yet, what it is for), the same in every
/// screen's sidebar: muted, where the rows' icons start.
class SidebarHint extends StatelessWidget {
  const SidebarHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: context.theme.sidebarStyle.groupStyle.itemStyle.padding
        .resolve(Directionality.of(context))
        .copyWith(top: context.tokens.gap, bottom: context.tokens.gap),
    child: Text(text, style: context.text.mutedSm),
  );
}

/// A section of a sidebar's scroll view: its [header] (a [SidebarHeader]), then [sliver] with
/// forui's group padding at its sides and below it; [grouped]: in a rounded group of the page
/// ([PageGroups], under [sidebarInGroups]).
class SidebarSection extends StatelessWidget {
  const SidebarSection({super.key, this.header, this.grouped = false, required this.sliver});

  final Widget? header;
  final bool grouped;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final style = context.theme.sidebarStyle.groupStyle;
    final bottom = style.childrenPadding.resolve(Directionality.of(context)).bottom;
    return SliverMainAxisGroup(
      slivers: [
        if (header case final header?) SliverToBoxAdapter(child: header),
        if (grouped)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              context.tokens.padding,
              context.tokens.gap / 2,
              context.tokens.padding,
              context.tokens.gap * 1.5,
            ),
            sliver: DecoratedSliver(
              decoration: PageGroups.box(context),
              sliver: SliverPadding(padding: style.padding, sliver: sliver),
            ),
          )
        else
          SliverPadding(
            padding: style.padding.copyWith(bottom: bottom),
            sliver: sliver,
          ),
      ],
    );
  }
}

/// A section's title, and its [action] (an icon) at the end, pressed: [onAction]. It is forui's
/// [FSidebarGroup] without children, its label a title, an [icon] before it when given (the
/// calendar's sections): grey and as big as a computer's close rows, a size over them for a finger.
/// A section that folds ([open] given) has a chevron after its title, turning
/// as it opens; a tap on the title folds or unfolds it ([onToggle]; none: it stays as it is).
class SidebarHeader extends StatelessWidget {
  const SidebarHeader({
    super.key,
    required this.label,
    this.icon,
    this.action,
    this.onAction,
    this.open,
    this.onToggle,
  });

  final String label;
  final IconData? icon;
  final Widget? action;
  final VoidCallback? onAction;
  final bool? open;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final style = context.isTouch ? context.text.lg.semiBold : context.text.mutedSm.semiBold;
    final text = Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    final title = switch (icon) {
      null => text,
      // As wide as it is: the chevron comes right after the title, as without an icon.
      final icon => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.gap * 0.75,
        children: [
          Icon(icon, size: (style.fontSize ?? 18) * 1.05, color: style.color),
          Flexible(child: text),
        ],
      ),
    };
    return FSidebarGroup(
      style: const .delta(childrenPadding: .value(EdgeInsets.zero)),
      label: switch (open) {
        null => title,
        final open => FTappable(
          semanticsExpanded: open,
          onPress: onToggle,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            // Room to hit it, above and below the title.
            padding: EdgeInsets.symmetric(vertical: context.tokens.gap / 2),
            child: Row(
              spacing: context.tokens.gap / 2,
              children: [
                Flexible(child: title),
                SidebarChevron(open: open),
              ],
            ),
          ),
        ),
      },
      action: action,
      onActionPress: onAction,
      children: const [],
    );
  }
}

/// A line down what an open folder holds, under its icon: [color] (the folder's own, softened:
/// [SidebarLine.of]) or, null, a hairline in the border's.
class SidebarLine {
  const SidebarLine([this.color]);

  /// The line of a folder drawn in [color]; the plain one without.
  SidebarLine.of(Color? color) : color = color?.withValues(alpha: color.a * 0.4);

  final Color? color;

  @override
  bool operator ==(Object other) => other is SidebarLine && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

/// A row's place in a section's sliver: [depth] levels in (forui's step for an item's
/// children), with forui's space between a group's items below it. [lines]: one per level from
/// the outermost in, down the whole slot, so the rows' lines join. [ruled]: a hairline over the row
/// from one side of its group to the other (between the rows of a page's group).
class SidebarRowSlot extends StatelessWidget {
  const SidebarRowSlot({
    super.key,
    this.depth = 0,
    this.lines = const [],
    this.ruled = false,
    required this.child,
  });

  final int depth;
  final List<SidebarLine> lines;
  final bool ruled;
  final Widget child;

  /// How tall a slot is with a row of one line of text in it: what a list that knows its rows'
  /// heights (a tree of thousands) lays them out at.
  static double extentOf(BuildContext context) {
    final group = context.theme.sidebarStyle.groupStyle, item = group.itemStyle;
    final text = item.textStyle.base, icon = item.iconStyle.base.size ?? 0;
    final line = MediaQuery.textScalerOf(context).scale(text.fontSize!) * (text.height ?? 1);
    return math.max(line, icon) + item.padding.vertical + group.childrenSpacing;
  }

  @override
  Widget build(BuildContext context) {
    final group = context.theme.sidebarStyle.groupStyle;
    final direction = Directionality.of(context), item = group.itemStyle;
    final indent = item.childrenPadding.resolve(direction).left;
    final slot = Padding(
      padding: EdgeInsetsDirectional.only(start: indent * depth, bottom: group.childrenSpacing),
      child: child,
    );
    if (lines.isEmpty && !ruled) return slot;
    final left = item.padding.resolve(direction).left, icon = item.iconStyle.base.size ?? 0;
    return CustomPaint(
      painter: _LinesPainter(
        lines: lines,
        start: left + icon / 2,
        rule: ruled ? (past: group.padding.resolve(direction).left, thick: context.hairline) : null,
        step: indent,
        plain: context.theme.colors.border,
        rtl: direction == TextDirection.rtl,
      ),
      child: slot,
    );
  }
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter({
    required this.lines,
    required this.start,
    required this.rule,
    required this.step,
    required this.plain,
    required this.rtl,
  });

  final List<SidebarLine> lines;
  final double start, step;
  final ({double past, double thick})? rule;
  final Color plain;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (rule case (:final past, :final thick)) {
      canvas.drawRect(Rect.fromLTWH(-past, 0, size.width + 2 * past, thick), Paint()..color = plain);
    }
    for (final (i, line) in lines.indexed) {
      final x = start + step * i, width = line.color == null ? 1.0 : 2.0;
      canvas.drawRect(
        Rect.fromLTWH((rtl ? size.width - x : x) - width / 2, 0, width, size.height),
        Paint()..color = line.color ?? plain,
      );
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) =>
      !listEquals(old.lines, lines) ||
      old.start != start ||
      old.rule != rule ||
      old.step != step ||
      old.plain != plain ||
      old.rtl != rtl;
}

/// A folder row's chevron at its end, as forui's nesting item draws it: pointing right while
/// the folder is shut, turning down as it opens.
class SidebarChevron extends StatelessWidget {
  const SidebarChevron({super.key, required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    final item = context.theme.sidebarStyle.groupStyle.itemStyle;
    return IconTheme(
      data: item.collapsibleIconStyle.resolve(const <FVariant>{}),
      child: AnimatedRotation(
        turns: open ? 0.25 : 0,
        duration: context.motion(Motion.chevron),
        curve: Curves.easeOut,
        child: item.collapsibleIcon(context),
      ),
    );
  }
}
