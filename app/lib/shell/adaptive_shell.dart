import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'folded_panel.dart';
import 'screen_bar_layer.dart';
import 'shell_state.dart';
import 'side_column.dart';
import 'sidebar_corner.dart';
import 'sidebar_reveal.dart';
import 'sidebar_toggle.dart';

/// The sidebar, the page and the inspector, placed by the window's width (internal DESIGN §3,
/// internal PLAN L1/L2):
/// - compact (under [ShellMetrics.regularBreakpoint]): the sidebar and the inspector are
///   drawers over the page, an edge swipe pulls one out ([SidebarReveal]);
/// - regular: the sidebar column left of the page and the inspector's right of it, a 1 px rule between
///   ([SideColumn]); drag the rule to resize one, past its narrowest to fold it away. The button and ⌃⌘S
///   slide a column open or shut, the page following; where the window has no room for both, one opening
///   shuts the other ([ShellMetrics.fitsBothColumns]).
///
/// Folding or unfolding the Duo only moves them: each sits under a [GlobalKey], so the tabs,
/// the page's scroll position and selection, and the sides' own state carry over. Where the sides go is
/// [ShellState.laidOut].
class AdaptiveShell extends ConsumerStatefulWidget {
  const AdaptiveShell({
    super.key,
    required this.sidebar,
    required this.page,
    required this.inspector,
    this.sidebarCorner,
    this.sidebarBar,
    this.inspectorAllowed = true,
    this.pageSwipe = true,
    this.drawer = true,
    this.pageBar = true,
  });

  final Widget sidebar;
  final Widget page;

  /// A button floating in the sidebar's bottom corner (Settings), or in the Duo's strip
  /// beside it ([SidebarCorner]).
  final Widget? sidebarCorner;

  /// The screens' bar: at the sidebar's bottom beside [sidebarCorner], at the screen's bottom
  /// left while the sidebar is hidden ([ScreenBarLayer]).
  final FloatingNavBar? sidebarBar;

  /// Whether [sidebarBar] may float over the page (not on a canvas: its toolbar docks on any
  /// edge); the page keeps room at its bottom for it ([BarRoom]).
  final bool pageBar;

  /// Whether the page has an inspector (Notes' pages; not To-do's or Calendar's): without,
  /// its column slides shut and a swipe from the right edge reveals nothing, the inspector
  /// still where it was for when it is allowed again.
  final bool inspectorAllowed;

  /// The right side's panel (the note's outline).
  final Widget inspector;

  /// Whether a swipe from the page's left edge may reveal the compact sidebar (not on a canvas,
  /// where it would draw).
  final bool pageSwipe;

  /// Whether a compact window has the sidebar as a drawer at all: not a phone's Notes, whose Home
  /// is the sidebar's page and whose left edge goes back (`BackEdge`, internal 1179). Without
  /// it, no edge reveals the sidebar and ☰, ⌃⌘S and the command show nothing.
  final bool drawer;

  @override
  ConsumerState<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends ConsumerState<AdaptiveShell> with TickerProviderStateMixin {
  final _sidebarKey = GlobalKey(debugLabel: 'sidebar');
  final _pageKey = GlobalKey(debugLabel: 'page');
  final _inspectorKey = GlobalKey(debugLabel: 'inspector');

  /// The regular column's width and whether it is folded away; kept across folds so it opens
  /// at the width it had.
  SideColumnController? _column;

  /// The column state last applied to [_column] (a drag changes the controller first).
  bool? _columnShown;

  /// The same three for the inspector's column.
  SideColumnController? _inspectorColumn;
  bool? _inspectorColumnShown;

  bool _layoutPending = false;

  @override
  void dispose() {
    _column?.dispose();
    _inspectorColumn?.dispose();
    super.dispose();
  }

  ShellNotifier get _shell => ref.read(shellProvider.notifier);

  /// Records a new layout after this frame (a provider can't change while widgets build).
  void _recordLayout() {
    if (_layoutPending) return;
    _layoutPending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _layoutPending = false;
      if (!mounted) return;
      final width = MediaQuery.sizeOf(context).width;
      _shell.laidOut(
        compact: ShellMetrics.isCompact(width),
        roomForBoth: context.tokens.metrics.fitsBothColumns(width),
      );
    });
  }

  /// Opens or shuts [column] for [shown]: sliding, unless this is the first layout or the
  /// user asked for less motion.
  void _show(SideColumnController column, bool shown, {required bool first}) =>
      column.show(shown, animate: !first && !MediaQuery.disableAnimationsOf(context));

  @override
  Widget build(BuildContext context) {
    ref.listen(pageRequestProvider, (_, _) => _shell.showPage());
    final width = MediaQuery.sizeOf(context).width;
    final compact = ShellMetrics.isCompact(width);
    final stored = ref.watch(shellProvider);
    final laid = stored.laidOut(compact: compact, roomForBoth: context.tokens.metrics.fitsBothColumns(width));
    if (laid != stored) _recordLayout();
    final state = widget.inspectorAllowed ? laid : laid.withoutInspector();
    final sidebar = KeyedSubtree(key: _sidebarKey, child: widget.sidebar);
    final page = KeyedSubtree(key: _pageKey, child: widget.page);
    final inspector = KeyedSubtree(key: _inspectorKey, child: widget.inspector);
    return compact ? _compact(state, sidebar, page, inspector) : _regular(state, sidebar, page, inspector);
  }

  /// A side column under the desktop's top band ([WindowCaption]): the one on the window
  /// buttons' side keeps the band (its content starts below them: the Mac's vault button),
  /// the other takes the window's top back.
  Widget _band(CaptionSide side, Widget child) {
    final caption = WindowCaption.maybeOf(context);
    if (caption == null || caption.side == side) return child;
    return MediaQuery.removePadding(context: context, removeTop: true, child: child);
  }

  /// The page under the desktop's top band: its tab row is the band, kept clear of the
  /// window's buttons at an end where they reach past the column there, [leading] or [trailing] wide
  /// ([CaptionRoom]).
  Widget _page(Widget child, {double leading = 0, double trailing = 0}) {
    final caption = WindowCaption.maybeOf(context);
    if (caption == null) return child;
    return CaptionRoom(
      leading: caption.side == CaptionSide.leading ? math.max(0, caption.extent - leading) : 0,
      trailing: caption.side == CaptionSide.trailing ? math.max(0, caption.extent - trailing) : 0,
      child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
    );
  }

  /// The sidebar with its corner's button and room for the bar, if it has them.
  Widget _corner(Widget sidebar, {required bool compact}) =>
      widget.sidebarCorner == null && widget.sidebarBar == null
      ? sidebar
      : SidebarCorner(compact: compact, button: widget.sidebarCorner, bar: widget.sidebarBar, child: sidebar);

  /// A side column's content: clear of the screen's notch and corners, but down to the
  /// screen's bottom edge, where its list scrolls under the home indicator (it keeps
  /// [MediaQuery]'s bottom padding as room at its end: [sideListEnd]).
  static Widget _sideSafe(Widget child, {bool left = true, bool right = true, bool top = true}) =>
      SafeArea(left: left, right: right, top: top, bottom: false, child: child);

  /// The inspector's: beside the Duo's camera it runs to the screen's edge, and its tabs keep clear of the
  /// camera themselves (`ShellInspector`).
  static Widget _inspectorSafe(BuildContext context, Widget inspector, {bool left = true}) =>
      _sideSafe(inspector, left: left, right: TopBand.cornerOf(context) != CameraCorner.right);

  static Widget _onFrame(Widget child) => SurfaceTheme(ThemeSurface.frame, child: child);

  Widget _compact(ShellState state, Widget sidebar, Widget page, Widget inspector) {
    final tokens = context.tokens;
    final bar = widget.sidebarBar;
    final places = CornerPlaces.of(context, compact: true, bar: bar, button: widget.sidebarCorner != null);
    return SidebarReveal(
      sidebarShown: widget.drawer && state.compactSidebarShown,
      onSidebarShown: _shell.setSidebarShown,
      inspectorShown: state.compactInspectorShown,
      onInspectorShown: _shell.setInspectorShown,
      pageSwipe: widget.pageSwipe,
      sidebarSwipe: widget.drawer,
      over: bar == null
          ? null
          : (context, sidebar, inspector) => ScreenBarLayer(
              places: places,
              sidebarWidth: MediaQuery.sizeOf(context).width,
              open: sidebar,
              away: inspector,
              floats: widget.pageBar,
            ),
      sidebar: ColoredBox(
        color: tokens.sidebarBackground,
        child: _onFrame(
          _corner(
            // Its first row is in the top band, as Home's vault (internal 1166), beside the clock
            // in the status bar's row (the folded Duo, internal 1100): the sidebar keeps the top
            // itself.
            _band(CaptionSide.leading, _sideSafe(sidebar, top: false)),
            compact: true,
          ),
        ),
      ),
      inspector: widget.inspectorAllowed
          ? ColoredBox(
              color: tokens.sidebarBackground,
              child: _onFrame(_band(CaptionSide.trailing, _inspectorSafe(context, inspector))),
            )
          : null,
      page: ColoredBox(
        color: tokens.colors.background,
        // The page applies the safe area itself: its header keeps clear, its body runs to the
        // screen's edges (PageFrame).
        child: BarRoom(room: widget.pageBar ? places.floatingRoom : 0, child: _page(page)),
      ),
    );
  }

  Widget _regular(ShellState state, Widget sidebar, Widget page, Widget inspector) {
    final tokens = context.tokens;
    final metrics = tokens.metrics;
    final width = MediaQuery.sizeOf(context).width;
    final shown = state.regularSidebarShown;
    final column = _column ??= SideColumnController(metrics.columnWidth, vsync: this, collapsed: !shown);
    column.limit = math.max(metrics.sidebarMinWidth, math.min(metrics.sidebarMaxWidth, width / 2));
    if (_columnShown != shown) {
      _show(column, shown, first: _columnShown == null);
      _columnShown = shown;
    }
    final places = CornerPlaces.of(
      context,
      compact: false,
      bar: widget.sidebarBar,
      button: widget.sidebarCorner != null,
    );
    final inspectorShown = state.regularInspectorShown;
    final right = _inspectorColumn ??= SideColumnController(
      metrics.columnWidth,
      vsync: this,
      collapsed: !inspectorShown,
    );
    // As wide as the page can spare, beside the sidebar (internal 1229: a terminal is in it).
    final sidebarWidth = shown ? column.openWidth : 0.0;
    right.limit = math.max(metrics.sidebarMinWidth, width - sidebarWidth - metrics.pageMinWidth);
    if (_inspectorColumnShown != inspectorShown) {
      _show(right, inspectorShown, first: _inspectorColumnShown == null);
      _inspectorColumnShown = inspectorShown;
    }
    Widget side(Widget child, {required bool shown}) => ColoredBox(
      color: tokens.sidebarBackground,
      child: ExcludeFocus(
        excluding: !shown,
        child: ExcludeSemantics(excluding: !shown, child: _onFrame(child)),
      ),
    );
    double barRoom({required bool beside}) => widget.pageBar && !beside ? places.floatingRoom : 0;
    final layout = SideColumns(
      leading: SideColumn(
        key: const ValueKey('sidebar-column'),
        column: column,
        minWidth: metrics.sidebarMinWidth,
        onDragged: (from) {
          // Folded away by the drag, it opens again as wide as it was before.
          if (column.collapsed && from > 0) column.size = from;
          if (column.collapsed == shown) _shell.setSidebarShown(!column.collapsed);
        },
        side: side(
          SidebarCaptionRow(
            child: _corner(_band(CaptionSide.leading, _sideSafe(sidebar, right: false)), compact: false),
          ),
          shown: shown,
        ),
      ),
      trailing: SideColumn(
        key: const ValueKey('inspector-column'),
        column: right,
        minWidth: metrics.sidebarMinWidth,
        onDragged: (from) {
          if (right.collapsed && from > 0) right.size = from;
          if (right.collapsed == inspectorShown) _shell.setInspectorShown(!right.collapsed);
        },
        side: BarRoom(
          room: barRoom(beside: shown),
          child: side(
            FoldedPanel(
              column: right,
              child: _band(CaptionSide.trailing, _inspectorSafe(context, inspector, left: false)),
            ),
            shown: inspectorShown,
          ),
        ),
      ),
      main: ListenableBuilder(
        listenable: Listenable.merge([column, right]),
        builder: (context, _) => BarRoom(
          room: barRoom(beside: column.settled.value),
          child: ColoredBox(
            color: tokens.colors.background,
            child: _page(
              _PageInsets(left: column.beside, right: right.beside, child: page),
              leading: column.beside,
              trailing: right.beside,
            ),
          ),
        ),
      ),
    );
    if (widget.sidebarBar == null) return layout;
    return Stack(
      fit: StackFit.expand,
      children: [
        layout,
        ListenableBuilder(
          listenable: column,
          builder: (context, _) => ScreenBarLayer(
            places: places,
            sidebarWidth: math.max(metrics.sidebarMinWidth, column.openWidth),
            open: column.openness,
            floats: widget.pageBar,
          ),
        ),
      ],
    );
  }
}

/// The page's safe area, kept in its [MediaQuery] for it to apply (PageFrame): at each side what reaches
/// past the column there ([left], [right] wide), so it shrinks away as a column comes in. On the unfolded
/// Duo a side the page meets keeps at least the page's padding, clear of the screen's rounded corners,
/// which its safe area doesn't allow for (with the sidebar hidden, the tabs ran into the top left corner);
/// the page's bars apply it, its body still runs to the edges.
class _PageInsets extends StatelessWidget {
  const _PageInsets({required this.left, required this.right, required this.child});

  final double left, right;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context), pad = media.padding, view = media.viewPadding;
    final display = View.of(context).display;
    final duo = ShellMetrics.isDuoScreen(display.size / display.devicePixelRatio, defaultTargetPlatform);
    final corner = duo ? context.tokens.padding : 0.0;
    double past(double inset, double column) => math.max(0, inset - column);
    return MediaQuery(
      data: media.copyWith(
        padding: pad.copyWith(
          left: past(math.max(pad.left, corner), left),
          right: past(math.max(pad.right, corner), right),
        ),
        viewPadding: view.copyWith(left: past(view.left, left), right: past(view.right, right)),
      ),
      child: child,
    );
  }
}
