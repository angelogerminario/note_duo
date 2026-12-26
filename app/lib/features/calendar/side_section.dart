import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// A section of the calendar's sidebar as the app's sidebar has them (Pinned, Files: a
/// [SidebarHeader] with a chevron after its title, here an [icon] before it),
/// its [child] folding away under it ([FCollapsible]). Folded is kept on this
/// device with the app sidebar's ([foldedSectionsPreference], `calendar-<id>`).
///
/// [rows]: its child is rows ([SidebarRowSlot]s, the calendars), at forui's group's margin as
/// the app sidebar's rows; else (Today, To-dos) at the rows' own margin. [action] at the
/// title's end, pressed: [onAction]; [menu] on a hold of the title (a right click).
class SideSection extends ConsumerWidget {
  const SideSection({
    super.key,
    required this.id,
    required this.title,
    required this.icon,
    this.action,
    this.onAction,
    this.words,
    this.startsFolded = false,
    this.menu = const [],
    this.rows = false,
    this.child = const SizedBox.shrink(),
    this.slivers,
  });

  /// Its key's (`side-<id>`) and the folded one's (`calendar-<id>`).
  final String id;
  final String title;
  final IconData icon;
  final IconData? action;
  final VoidCallback? onAction;

  /// Said in small letters at the title's end, a button with [onAction] (in place of [action]).
  final String? words;

  /// Folded until it is opened here (what is kept is that it is open, `calendar-<id>-open`).
  final bool startsFolded;
  final List<FItemGroupMixin> menu;
  final bool rows;
  final Widget child;

  /// In place of [child]: sections of their own under this one's title.
  final List<Widget>? slivers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folded = startsFolded ? 'calendar-$id-open' : 'calendar-$id';
    final open = ref.watch(
      foldedSectionsPreference.provider.select((all) => all.contains(folded) == startsFolded),
    );
    final group = context.theme.sidebarStyle.groupStyle;
    final bottom = group.childrenPadding.resolve(TextDirection.ltr).bottom;
    final side = rows
        ? group.padding.resolve(TextDirection.ltr).copyWith(top: 0, bottom: 0)
        : EdgeInsets.symmetric(horizontal: context.tokens.gap);
    void toggle() => unawaited(ref.read(devicePreferencesProvider.notifier).toggleFold(folded));
    Widget header = SidebarHeader(
      key: Key('side-$id-header'),
      icon: icon,
      label: title,
      open: open,
      onToggle: toggle,
      action: switch ((words, action)) {
        (final words?, _) => Text(
          words,
          key: Key('side-$id-action'),
          maxLines: 1,
          style: context.text.mutedXs.copyWith(color: onAction == null ? null : context.theme.colors.primary),
        ),
        (_, final icon?) => Icon(icon, key: Key('side-$id-action')),
        _ => null,
      },
      // Words that do nothing of their own are part of the title.
      onAction: onAction ?? (words == null ? null : toggle),
    );
    if (menu.isNotEmpty) header = AppContextMenu(menu: menu, child: header);
    return SliverMainAxisGroup(
      key: Key('side-$id'),
      slivers: [
        SliverToBoxAdapter(child: header),
        if (slivers case final slivers?) ...[
          if (open) ...slivers,
        ] else
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(bottom: bottom),
              child: _Fold(
                open: open,
                child: Padding(padding: side, child: child),
              ),
            ),
          ),
      ],
    );
  }
}

/// [child] folding away upward ([open] false), as the app's sidebar folds a section.
class _Fold extends StatelessWidget {
  const _Fold({required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: open ? 1 : 0),
    duration: context.motion(Motion.slow),
    curve: Curves.easeOutCubic,
    builder: (_, t, child) => FCollapsible(value: t, child: child!),
    child: child,
  );
}
