import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'history_button.dart';
import 'page_header.dart';
import 'shell_state.dart';
import 'sidebar_toggle.dart';
import 'slide_edges.dart';
import 'strip_tab.dart';
import 'tab_drag.dart';
import 'tab_widths.dart';

/// The tabs above the page, on every width (internal FORUI L7; their shape: `tab_shape.dart`): each tab a
/// folder tinted with the accent holding its icon, title and ×; the active one a stronger tint flowing into
/// the bar under it; `+` right after the last tab; a menu per tab (long press, right click). Tabs share the
/// width evenly between a minimum and a maximum, then the strip scrolls; the open one is as wide as its name
/// needs ([TabWidths]).
///
/// Drag a tab to move it: with a mouse always; by touch while the tabs fit. Once the strip
/// scrolls, a sideways swipe scrolls it instead (internal DESIGN §6). Dragged out of the strip, a
/// tab floats to another place in the page ([TabDragController], `PaneSplit`).
///
/// On Home the page has no bar under the tabs: its open tab is the page's own sheet, the sidebar's
/// button stands before the tabs while the sidebar is away and 🔍 at the row's end, on the side you are in; ‹ › while there
/// is a page to go to, the inspector's button while it is open (to close it).
///
/// It is side [pane]'s strip; the side not [focused] draws its tabs grey. [merged]: two
/// sides on a page with room for one, it holds both sides' tabs (the left side's first), the
/// focused side's open tab open; a tab moved past where they meet changes side.
class TabStrip extends ConsumerStatefulWidget {
  const TabStrip({
    super.key,
    required this.workspace,
    this.pane = 0,
    this.focused = true,
    this.merged = false,
  });

  final Workspace workspace;
  final int pane;
  final bool focused;
  final bool merged;

  @override
  ConsumerState<TabStrip> createState() => _TabStripState();
}

/// The space at the strip's ends.
const _pad = 4.0;

class _TabStripState extends ConsumerState<TabStrip> implements TabStripZone {
  final _scroll = ScrollController();
  final _list = GlobalKey<ReorderableListState>();

  /// A tab is being moved along the strip.
  var _reordering = false;

  /// Where the tabs start in the strip and their widths, as last laid out.
  double _listStart = 0;
  TabWidths _widths = const TabWidths(count: 0, each: 1);

  /// The tab that has the room for its name: the open one, except while one is dragged (the list holds
  /// its place at the width it was picked up with).
  int? _wide;

  /// The active tab's index at the last build: a change brings it into view ([_bringIntoView]).
  int? _shown;

  TabDragController? _drag;

  WorkspaceNotifier get _workspace => ref.read(workspaceProvider.notifier);

  WorkspacePane get _pane => widget.workspace.panes[widget.pane.clamp(0, widget.workspace.panes.length - 1)];

  /// The tabs it shows: its side's, or both sides' ([TabStrip.merged]).
  List<WorkspaceTab> get _tabs => widget.merged ? widget.workspace.allTabs.toList() : _pane.tabs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final drag = TabDrag.maybeOf(context);
    if (drag != _drag) _unregister();
    _drag = drag;
  }

  void _unregister() {
    if (_drag?.strips[widget.pane] == this) _drag!.strips.remove(widget.pane);
  }

  @override
  void didUpdateWidget(TabStrip old) {
    super.didUpdateWidget(old);
    if (old.pane != widget.pane && _drag?.strips[old.pane] == this) _drag!.strips.remove(old.pane);
  }

  @override
  void dispose() {
    _unregister();
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the strip to the tab at [index] when it's out of view (by its place: a tab far
  /// along a long strip isn't built yet).
  void _bringIntoView(int index) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final start = _widths.startOf(index), width = _widths.of(index), view = position.viewportDimension;
    if (start >= position.pixels && start + width <= position.pixels + view) return;
    final to = math.min(math.max(0.0, start - (view - width) / 2), position.maxScrollExtent);
    final over = context.motion(Motion.move);
    if (over == Duration.zero) return position.jumpTo(to);
    position.animateTo(to, duration: over, curve: Motion.ease).ignore();
  }

  /// Whether the tabs are wider than the strip (it scrolls).
  bool _scrolls() => _scroll.hasClients && _scroll.position.maxScrollExtent > 0;

  void _reorder(int from, int to) {
    if (widget.merged) return _workspace.moveInAll(_tabs[from].id, to);
    final ids = [for (final tab in _pane.tabs) tab.id];
    ids.insert(to, ids.removeAt(from));
    _workspace.reorder(ids);
  }

  @override
  Rect get globalRect {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  ({int index, double x}) insertionAt(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(global);
    final scrolled = _scroll.hasClients ? _scroll.offset : 0.0;
    final index = _widths.nearest(local.dx - _listStart + scrolled);
    final end =
        _listStart +
        (_scroll.hasClients ? _scroll.position.viewportDimension : _widths.startOf(_widths.count));
    final x = (_listStart + _widths.startOf(index) - scrolled).clamp(_listStart, end);
    return (index: index, x: box.localToGlobal(Offset(x, 0)).dx);
  }

  /// Watches a press on the tab at [index] (whose box [tab] is) for it to tear off.
  void _track(PointerDownEvent event, int index, BuildContext tab) {
    final box = tab.findRenderObject();
    if (_drag == null || widget.merged || box is! RenderBox || index >= _pane.tabs.length) return;
    _drag!.track(
      event,
      tab: _pane.tabs[index],
      pane: widget.pane,
      index: index,
      origin: box.localToGlobal(Offset.zero) & box.size,
      onTearOff: () {
        _reordering = false;
        _list.currentState?.cancelReorder();
      },
      held: () => _reordering,
    );
  }

  /// The room the window's buttons take at each end of the strip ([CaptionRoom], a desktop's
  /// top band): what they reach past the strip's end.
  ({double leading, double trailing}) _room(BuildContext context) {
    final room = CaptionRoom.maybeOf(context);
    if (room == null) return (leading: 0, trailing: 0);
    double past(double extent) => extent > 0 ? math.max(0.0, extent - _pad) : 0.0;
    return (leading: past(room.leading), trailing: past(room.trailing));
  }

  /// The page's buttons in the row, where it has no bar of its own (Home).
  ({List<Widget> start, List<Widget> end}) _buttons(WorkspaceTab tab, bool home, bool beside) =>
      !home || !widget.focused
      ? const (start: [], end: [])
      : (
          start: [
            if (!beside) const SidebarToggle(),
            if (tab.canGoBack) HistoryButton(tab: tab, forward: false),
            if (tab.canGoForward) HistoryButton(tab: tab, forward: true),
          ],
          end: [
            const PageSearchButton(),
            if (ref.watch(shellProvider.select((s) => s.inspectorShown))) const InspectorToggle(),
          ],
        );

  /// The tabs' widths: the strip's width shared evenly, within the limits, once the tab at [wide] has
  /// what its name needs; [buttons]: the row's besides the +.
  TabWidths _share(
    BuildContext context,
    double width,
    ({double leading, double trailing}) room,
    int buttons,
    int wide,
  ) {
    final metrics = context.tokens.metrics;
    final compact = MediaQuery.sizeOf(context).width < ShellMetrics.regularBreakpoint;
    // `+`, the strip's ends and the window's buttons; a tab's slot holds its feet.
    final reserved =
        context.theme.style.sizes.field.sm * (1 + buttons) + 3 * _pad + room.leading + room.trailing;
    return TabWidths.share(
      width - reserved,
      count: _tabs.length,
      least: metrics.tabMinWidth(compact: compact),
      most: metrics.tabMaxWidth + 2 * StripTab.shape.foot,
      wide: wide,
      needed: wide < 0 ? 0 : StripTab.widthFor(context, _tabs[wide].destination.title),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SlideEdges.sidebarBesideOf(context),
    builder: (context, beside, _) => _strip(context, sidebarBeside: beside),
  );

  Widget _strip(BuildContext context, {required bool sidebarBeside}) {
    final workspace = widget.workspace;
    final tabs = _tabs;
    final room = _room(context);
    final home = _pane.activeTab.destination is HomeDestination;
    final buttons = _buttons(_pane.activeTab, home, sidebarBeside);
    final toggles = home && widget.focused && !sidebarBeside;
    if (!widget.merged) _drag?.strips[widget.pane] = this;
    return SizedBox(
      key: const Key('tab-strip'),
      height: WindowCaption.tabRowOf(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final active = widget.merged
              ? tabs.indexWhere((t) => t.id == workspace.activeId)
              : _pane.activeIndex;
          if (!_reordering) _wide = active < 0 ? null : tabs[active].id;
          final widths = _widths = _share(
            context,
            constraints.maxWidth,
            room,
            buttons.start.length + buttons.end.length,
            tabs.indexWhere((t) => t.id == _wide),
          );
          _listStart = room.leading + _pad + buttons.start.length * context.theme.style.sizes.field.sm;
          if (active != _shown) {
            _shown = active;
            if (active >= 0) WidgetsBinding.instance.addPostFrameCallback((_) => _bringIntoView(active));
          }
          final list = Row(
            children: [
              SizedBox(key: const Key('tab-room-leading'), width: room.leading),
              const SizedBox(width: _pad),
              ...buttons.start,
              Flexible(
                child: ReorderableList(
                  key: _list,
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  shrinkWrap: true,
                  itemCount: tabs.length,
                  // The dragged tab becomes the active one.
                  onReorderStart: (index) {
                    _reordering = true;
                    _workspace.activate(tabs[index].id);
                  },
                  onReorderEnd: (_) => setState(() => _reordering = false),
                  onReorderItem: _reorder,
                  itemBuilder: (context, index) => StripTab(
                    key: ValueKey(tabs[index].id),
                    workspace: workspace,
                    pane: widget.merged ? workspace.paneOf(tabs[index].id) ?? 0 : widget.pane,
                    merged: widget.merged,
                    tab: tabs[index],
                    index: index,
                    width: widths.of(index),
                    active: index == active,
                    focused: widget.focused,
                    bare: home,
                    touchDrags: () => !_scrolls(),
                    onPress: _track,
                  ),
                ),
              ),
              const SizedBox(width: _pad),
              toolbarTip('New Tab', FButton.icon(
                key: const Key('tab-new'),
                variant: .ghost,
                size: .sm,
                semanticsLabel: 'New Tab',
                onPress: () => _workspace.openInNewTab(Destination.home, widget.pane),
                child: const Icon(AppIcons.add),
              )),
              const SizedBox(width: _pad),
            ],
          );
          final row = Row(
            children: [
              Expanded(
                child: AtEdge(button: toggles ? SidebarToggle.widthOf(context) : 0, child: list),
              ),
              ...buttons.end,
              if (buttons.end.isNotEmpty) const SizedBox(width: _pad),
              SizedBox(key: const Key('tab-room-trailing'), width: room.trailing),
            ],
          );
          // The row's bottom line: over the closed tabs' feet, covered by the open one's.
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Rule(
                  color: home
                      ? context.tokens.color('border')
                      : widget.focused
                      ? context.tokens.pageEdge
                      : context.tokens.idleEdge,
                ),
              ),
              Positioned.fill(child: row),
            ],
          );
        },
      ),
    );
  }
}
