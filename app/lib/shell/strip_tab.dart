import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'app_keys.dart';
import 'destination_icon.dart';
import 'tab_drag.dart';
import 'tab_shape.dart';

/// A tab press doesn't shrink it (a folder tab stays put, as the Mac's and iPad's tabs do).
final _still = FTappableStyleDelta.delta(motion: FTappableMotion.none);

/// One tab of the `TabStrip`: icon, title and × (on the active tab, and on a hovered one with a
/// mouse, unless it is narrow: its name has the room); a menu (long press, right click); torn off, it stays faintly in place.
class StripTab extends ConsumerStatefulWidget {
  const StripTab({
    super.key,
    required this.workspace,
    required this.pane,
    this.merged = false,
    required this.tab,
    required this.index,
    required this.width,
    required this.active,
    required this.focused,
    this.bare = false,
    required this.touchDrags,
    required this.onPress,
  });

  final Workspace workspace;
  final int pane;

  /// In a strip of both sides' tabs (a page with room for one): its menu doesn't offer sides,
  /// and Close Other Tabs closes both sides' others.
  final bool merged;
  final WorkspaceTab tab;
  final int index;
  final double width;
  final bool active;

  /// Its side is the focused one (its tabs in the accent's tints, the other side's grey).
  final bool focused;

  /// The open page has no bar (Home): its tab is the page's own sheet, in its colour.
  final bool bare;

  /// Whether a touch drag moves the tab now (the tabs fit) rather than scrolling the strip.
  final bool Function() touchDrags;

  /// A press on it, for it to tear off: the event, its index and its context.
  final void Function(PointerDownEvent event, int index, BuildContext tab) onPress;

  @override
  ConsumerState<StripTab> createState() => _StripTabState();

  /// The tabs' folder shape.
  static const shape = TabShape();

  /// Narrower, a closed tab has no × (its menu closes it).
  static const narrow = 140.0;

  static const _before = 10.0, _icon = 16.0, _between = 6.0;

  /// How wide the open tab is with all of [title] in it.
  static double widthFor(BuildContext context, String title) {
    final words = TextPainter(
      text: TextSpan(text: title, style: context.text.sm.medium),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final width = words.width.ceilToDouble();
    words.dispose();
    return 2 * shape.foot + _before + _icon + 2 * _between + width + _CloseButton.widthOf(context) + 1;
  }
}

class _StripTabState extends ConsumerState<StripTab> {
  var _hovered = false;

  /// Starts moving the tab at once on a mouse press; on a touch only while the tabs fit (a
  /// tap or a long press that doesn't move stays the button's and the menu's).
  void _down(PointerDownEvent event) {
    widget.onPress(event, widget.index, context);
    final touch = event.kind == PointerDeviceKind.touch || event.kind == PointerDeviceKind.stylus;
    if (touch && !widget.touchDrags()) return;
    SliverReorderableList.maybeOf(context)?.startItemDragReorder(
      index: widget.index,
      event: event,
      recognizer: ImmediateMultiDragGestureRecognizer(debugOwner: this)
        ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context),
    );
  }

  List<FItemGroupMixin> _menu(WorkspaceNotifier workspace) {
    final merged = widget.merged;
    final tabs = merged
        ? widget.workspace.allTabs.toList()
        : widget.workspace.panes[widget.pane.clamp(0, widget.workspace.panes.length - 1)].tabs;
    final id = widget.tab.id;
    final split = widget.workspace.isSplit && !merged;
    final splits = TabDrag.maybeOf(context)?.enabled ?? false;
    return [
      FItemGroup(
        children: [
          MenuAction(
            icon: AppIcons.add,
            title: 'New Tab',
            shortcut: shortcutLabel(AppKeys.newTab),
            onPress: () => workspace.openInNewTab(),
          ),
          MenuAction(
            icon: AppIcons.close,
            title: 'Close Tab',
            shortcut: shortcutLabel(AppKeys.closeTab),
            onPress: () => workspace.close(id),
          ),
          MenuAction(
            icon: FLucideIcons.copyX,
            title: 'Close Other Tabs',
            onPress: tabs.length > 1 ? () => workspace.closeOthers(id, everywhere: merged) : null,
          ),
        ],
      ),
      if (split)
        FItemGroup(
          children: [
            MenuAction(
              icon: widget.pane == 0 ? FLucideIcons.panelRight : FLucideIcons.panelLeft,
              title: widget.pane == 0 ? 'Move to Right Side' : 'Move to Left Side',
              onPress: () => workspace.moveToPane(id, 1 - widget.pane),
            ),
          ],
        )
      else if (splits)
        FItemGroup(
          children: [
            MenuAction(
              icon: FLucideIcons.panelRight,
              title: 'Split Right',
              onPress: () => workspace.splitOff(id),
            ),
            MenuAction(
              icon: FLucideIcons.panelLeft,
              title: 'Split Left',
              onPress: () => workspace.splitOff(id, right: false),
            ),
          ],
        ),
      FItemGroup(
        children: [
          MenuAction(
            icon: FLucideIcons.undo2,
            title: 'Reopen Closed Tab',
            shortcut: shortcutLabel(AppKeys.reopenTab),
            onPress: widget.workspace.canReopenClosedTab ? () => workspace.reopenClosedTab() : null,
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.read(workspaceProvider.notifier);
    final id = widget.tab.id;
    final destination = widget.tab.destination;
    final colors = context.theme.colors, tokens = context.tokens, text = context.text;
    final active = widget.active;
    // The other side's grey tabs are the bar's grounds.
    final quiet = active || !widget.focused ? tokens.barMuted : tokens.tabMuted;
    final closes = active || (_hovered && widget.width >= StripTab.narrow * tokens.scaling);
    final tab = Listener(
      onPointerDown: _down,
      child: AppContextMenu(
        menu: _menu(workspace),
        child: SizedBox(
          width: widget.width,
          child: FTappable(
            style: _still,
            selected: active,
            onPress: () => workspace.activate(id),
            onHoverChange: (hovered) => setState(() => _hovered = hovered),
            builder: (context, variants, _) {
              final touched =
                  variants.contains(FTappableVariant.hovered) || variants.contains(FTappableVariant.pressed);
              return TweenAnimationBuilder<double>(
                tween: Tween(end: active ? 1 : 0),
                duration: Motion.light,
                curve: Curves.easeOut,
                builder: (context, lift, child) => CustomPaint(
                  painter: TabPainter(
                    shape: StripTab.shape.rounded(tokens.roundness),
                    lift: lift,
                    hover: touched ? 1 : 0,
                    fill: widget.bare
                        ? tokens.color('background')
                        : widget.focused
                        ? tokens.activeTab
                        : tokens.idleTab,
                    rest: widget.focused ? tokens.tab : tokens.idleRest,
                    edge: widget.bare
                        ? tokens.color('border')
                        : widget.focused
                        ? tokens.pageEdge
                        : tokens.idleEdge,
                  ),
                  child: child,
                ),
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: StripTab.shape.foot + StripTab._before,
                    // The ×'s target runs to the tab's edge.
                    end: closes ? StripTab.shape.foot : StripTab.shape.foot + 4,
                    top: StripTab.shape.top,
                  ),
                  child: Row(
                    spacing: StripTab._between,
                    children: [
                      Icon(
                        destinationIcon(context, destination),
                        size: StripTab._icon,
                        color: active && widget.focused ? tokens.barAccent : quiet,
                      ),
                      Expanded(
                        child: Text(
                          destination.title,
                          key: ValueKey('tab-title-$id'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: active && !widget.bare
                              ? text.sm.medium.copyWith(color: tokens.barText)
                              : active
                              ? text.sm.medium.copyWith(color: tokens.color('foreground'))
                              : text.sm.copyWith(color: quiet),
                        ),
                      ),
                      if (closes)
                        _CloseButton(
                          key: ValueKey('tab-close-$id'),
                          accent: widget.focused,
                          ink: quiet,
                          lit: active
                              ? (widget.bare ? tokens.color('foreground') : tokens.barText)
                              : colors.foreground,
                          onPress: () => workspace.close(id),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    // Torn off, it stays in the strip faintly until it lands or flies back.
    final drag = TabDrag.maybeOf(context);
    if (drag == null) return tab;
    return ListenableBuilder(
      listenable: drag,
      builder: (context, child) => AnimatedOpacity(
        opacity: drag.dragging?.tab.id == id && drag.landed != true ? 0.35 : 1,
        duration: Motion.light,
        child: child,
      ),
      child: tab,
    );
  }
}

/// A tab's ×: on a soft disc, the accent's on the side you are in ([accent]) and grey on the other, stronger
/// under the mouse and pressed. Its target is as tall as the tab and, touched, a finger wide.
class _CloseButton extends StatelessWidget {
  const _CloseButton({
    super.key,
    required this.accent,
    required this.ink,
    required this.lit,
    required this.onPress,
  });

  final bool accent;

  /// The ×'s colour on its tab, and under the mouse.
  final Color ink, lit;
  final VoidCallback onPress;

  static double _discOf(BuildContext context) => 20 * context.tokens.scaling;
  static double widthOf(BuildContext context) => context.isTouch ? 44 : _discOf(context) + 8;

  @override
  Widget build(BuildContext context) {
    final disc = _discOf(context), tint = accent ? context.tokens.barAccent : lit;
    return toolbarTip('Close Tab', FTappable(
      style: _still,
      semanticsLabel: 'Close Tab',
      onPress: onPress,
      builder: (context, variants, _) {
        final lit =
            variants.contains(FTappableVariant.hovered) || variants.contains(FTappableVariant.pressed);
        return SizedBox(
          width: widthOf(context),
          height: double.infinity,
          child: Center(
            child: AnimatedContainer(
              duration: Motion.light,
              width: disc,
              height: disc,
              decoration: ShapeDecoration(
                shape: context.tokens.pill(),
                color: tint.withValues(alpha: lit ? 0.26 : 0.12),
              ),
              child: Icon(AppIcons.close, size: disc * 0.6, color: lit ? this.lit : ink),
            ),
          ),
        );
      },
    ));
  }
}
