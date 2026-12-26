import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'back_edge.dart';
import 'find_bar.dart';
import 'page_kind.dart';
import 'page_top.dart';
import 'phone_menus.dart';

/// A page of Notes on a phone (internal 1079: Home and the sidebar in one page): the open
/// tab's [body] on the whole screen, under the status bar too. Home has nothing over it: its
/// page is the sidebar's, the bar of screens under it. Another page has the same top on every
/// type (internal 1187): one plain bar ([PageTop]) under the status bar (beside the camera on the
/// Duo, internal 1091), ‹ back with where it leads, Undo, ⋯ its menu ([pageMenu]). A note,
/// flashcards and a board show their name large in the page: it takes ‹'s words' place once it has
/// gone under the bar (internal 1182); other types show it always. A tap on it scrolls to the
/// top. A swipe right goes back, from the left edge ([BackEdge], internal 1179) and on iOS from
/// anywhere ([BackSwipeArea], internal 1907), the page under the finger over the one it
/// goes back to ([pageFor] builds that, internal 1221), except on a canvas and a PDF, where it draws
/// ([PageKind.drawsFromEdge]). No tabs (internal 1183).
///
/// A line under the bar shows the page went under it (always on a board, which lies under it at any
/// place). Find in the page is a bar floating at the bottom ([FindBar]), the page and its top as they
/// were. A page opened slides in over the one left, back slides it away ([PagePush], internal 1093),
/// its bar with it; Home is gone back to.
class PhoneFrame extends ConsumerStatefulWidget {
  const PhoneFrame({
    super.key,
    required this.workspace,
    required this.tab,
    required this.body,
    required this.pageFor,
  });

  final Workspace workspace;

  /// The tab shown (the focused side's).
  final WorkspaceTab tab;
  final Widget body;

  /// The page of [HistoryEntry] in a tab, as [body] is the shown one's: the page a swipe back
  /// uncovers.
  final Widget Function(WorkspaceTab tab, HistoryEntry entry) pageFor;

  /// The top of a page: below its bar ([PageTop]), with a little room.
  static double pageTop(BuildContext context) => TopBand.bottomOf(context) + context.tokens.gap / 2;

  /// How far a page with its name large scrolls before the title shows at the top: the name's
  /// line has gone under the band (its size and its room).
  static double titleAfter(BuildContext context) => context.tokens.editor.titleSize + 12;

  @override
  ConsumerState<PhoneFrame> createState() => _PhoneFrameState();
}

/// [child], a page: under the status bar (its lists start below it, or below the bar at the top), its
/// end where the shell left room for the bar of screens. It alone reads all of the window, which the
/// keyboard changes at each frame of its rise: the frame around the page isn't built again with it.
class _PageRoom extends StatelessWidget {
  const _PageRoom({required this.home, required this.child});

  /// Home has no bar at its top.
  final bool home;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = home ? media.padding.top : PhoneFrame.pageTop(context);
    return MediaQuery(
      data: media.copyWith(padding: media.padding.copyWith(left: 0, right: 0, top: top)),
      child: child,
    );
  }
}

class _PhoneFrameState extends ConsumerState<PhoneFrame> {
  bool _scrolled = false, _titled = false;

  /// A board and a picture have no top to scroll from: always something under the bar.
  static bool _alwaysLined(Destination destination) => switch (PageKind.of(destination)) {
    PageKind.canvas || PageKind.picture => true,
    _ => false,
  };

  /// How the page shown came in.
  PageMove _move = PageMove.none;

  /// The page's own scroll, for a tap on the title.
  ScrollPosition? _position;

  /// The left edge's swipe back, driving the page's [PagePush]; first a step back inside the page
  /// (a deck's study round, `PageBack`).
  late final _swipe = PageSwipe(first: () => ref.read(pageBackProvider(widget.tab.current.id)).swipe);

  /// The page a swipe back uncovers: where ‹ goes ([Workspace.phoneBack]), as it will show.
  ({Object id, Widget child})? _under() {
    final back = widget.workspace.activate(widget.tab.id).phoneBack();
    final tab = back.activeTab, entry = tab.current;
    if (entry.id == widget.tab.current.id) return null;
    final home = tab.destination is HomeDestination;
    final offset = ref.read(workspaceProvider.notifier).viewOf(entry).scrollOffset;
    return (
      id: entry.id,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _PageRoom(home: home, child: widget.pageFor(tab, entry)),
          if (!home)
            PageTop(
              workspace: back,
              tab: tab,
              titled: offset > PhoneFrame.titleAfter(context) || !PageKind.of(tab.destination).namesItself,
              lined: offset > 6 || _alwaysLined(tab.destination),
              onTitle: () {},
              onMore: (_) {},
            ),
        ],
      ),
    );
  }

  /// The first look at the theme (the name's size) has been taken.
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    _placed(_left);
  }

  /// How far down the page was left.
  double get _left => ref.read(workspaceProvider.notifier).viewOf(widget.tab.current).scrollOffset;

  void _placed(double offset) {
    _scrolled = offset > 6;
    _titled = offset > PhoneFrame.titleAfter(context);
  }

  @override
  void didUpdateWidget(PhoneFrame old) {
    super.didUpdateWidget(old);
    // Another page: the bars come back whole.
    if (old.tab.current.id != widget.tab.current.id) {
      _position = null;
      _placed(_left);
      // Home is the root: arriving there is going back, leaving it going on.
      _move = old.tab.id != widget.tab.id
          ? PageMove.none
          : widget.tab.destination is HomeDestination
          ? PageMove.pop
          : old.tab.destination is HomeDestination
          ? PageMove.push
          : widget.tab.lastStepWasBack
          ? PageMove.pop
          : PageMove.push;
    } else {
      // The same page (its title renamed): nothing comes in.
      _move = PageMove.none;
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n.context case final context?) _position = Scrollable.maybeOf(context)?.position ?? _position;
    return _follow(n.metrics);
  }

  /// A list laid out anew (a deck back from its study round, at its top) scrolls nothing: the
  /// bars follow where it stands.
  bool _onMetrics(ScrollMetricsNotification n) =>
      n.depth == 0 && n.metrics.axis == Axis.vertical && _follow(n.metrics);

  bool _follow(ScrollMetrics metrics) {
    final scrolled = metrics.pixels > 6;
    final titled = metrics.pixels > PhoneFrame.titleAfter(context);
    if (scrolled != _scrolled || titled != _titled) {
      outsideFrame(() {
        if (!mounted) return;
        setState(() {
          _scrolled = scrolled;
          _titled = titled;
        });
      });
    }
    return false;
  }

  /// A tap on the title: the page back to its top (iOS's status bar tap).
  void _toTop() {
    final position = _position;
    if (position == null || !position.hasPixels) return;
    final over = context.motion(Motion.page);
    if (over == Duration.zero) return position.jumpTo(position.minScrollExtent);
    position.animateTo(position.minScrollExtent, duration: over, curve: Curves.easeOutCubic).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final destination = tab.destination;
    final home = destination is HomeDestination;
    final find = PageKind.of(destination).finds ? ref.watch(pageFindProvider(tab.current.id)) : null;
    // A canvas and a PDF take drags anywhere: their ‹ goes back.
    final swipes = !home && !PageKind.of(destination).drawsFromEdge;
    // One shape whether the page finds or not (Home doesn't): a page opened from Home moves, not
    // built anew.
    final page = _PageRoom(
      home: home,
      child: FindRoom(
        find: find,
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.body),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // The page and its floating buttons move as one.
        BackSwipeArea(
          takes: () => swipes,
          onStart: _swipe.start,
          onUpdate: _swipe.update,
          onEnd: _swipe.end,
          child: PagePush(
            id: tab.current.id,
            move: _move,
            color: context.theme.colors.background,
            swipe: _swipe,
            under: _under,
            onSwiped: () => goBackOnPhone(ref, widget.tab),
            child: Stack(
              fit: StackFit.expand,
              children: [
                page,
                if (!home)
                  ValueListenableBuilder(
                    valueListenable: ref.watch(pageBareProvider(tab.current.id)),
                    builder: (context, bare, _) => PageTop(
                      workspace: widget.workspace.activate(tab.id),
                      tab: tab,
                      away: bare,
                      titled: _titled || !PageKind.of(destination).namesItself,
                      lined: _scrolled || _alwaysLined(destination),
                      onTitle: _toTop,
                      onMore: _openMenu,
                    ),
                  ),
              ],
            ),
          ),
        ),
        // From the edge it also wins over what scrolls sideways.
        if (swipes) BackEdge(swipe: _swipe),
        if (find != null) FindBar(key: ValueKey('find ${tab.current.id}'), find: find),
      ],
    );
  }

  /// The page's menu ([pageMenu]) by [anchor] (⋯); its box is where an iPad's share sheet
  /// points.
  void _openMenu(BuildContext anchor) {
    final box = anchor.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    showMenuOverlay(
      context: anchor,
      key: const Key('more-menu'),
      menu: pageMenu(context, ref, widget.tab, origin),
    );
  }
}
