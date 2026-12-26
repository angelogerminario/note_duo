import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../cards/canvas_card.dart';
import '../cards/card_overflow.dart';
import '../cards/card_strip.dart';
import '../cards/web_page.dart';
import '../recording/canvas_recordings.dart';
import 'edge_layer.dart';
import 'far_layer.dart';
import 'ink_layer.dart';

/// What the board shows, in canvas points. Rebuilt when the set of nodes near the view
/// changes, not on every frame of a pan. Zoomed out, names take the place of the cards
/// ([FarView]), which aren't built then; zooming in again they are built a few a frame, their
/// names staying until each is there.
class BoardWorld extends StatefulWidget {
  const BoardWorld({
    super.key,
    required this.doc,
    required this.viewport,
    required this.size,
    required this.palette,
    this.pages,
    this.hidden,
    this.opens = false,
    this.recordings,
    this.overflow,
  });

  final CanvasDoc doc;

  /// The card being edited (drawn over the board by its editor), at the zoom it is asked at.
  final String? Function(double scale)? hidden;
  final BoardViewport viewport;
  final Size size;
  final CanvasPalette palette;

  /// The keys of the web cards' pages; null: web cards show their address (a board in a note).
  final WebPageKeys? pages;

  /// Whether the cards' title strips have the ↗ (the board's input opens them; not in a note).
  final bool opens;

  /// The canvas's recordings: a recording card's player, and what it wrote faint until it is
  /// played (CANVAS.md §4 "Recordings"); null in a note.
  final CanvasRecordings? recordings;

  /// Hears which text cards have more text than room, and says which show all of it; null in a
  /// note.
  final CardOverflow? overflow;

  @override
  State<BoardWorld> createState() => _BoardWorldState();
}

class _BoardWorldState extends State<BoardWorld> {
  late Set<String> _near = _nearView();
  late _Stage _stage = _stageOf(widget.viewport.scale);

  /// The cards built: all those near the view, except from far ([_Stage.names]) and while they
  /// come back a few at a time ([_filling]).
  Set<String> _built = const {};
  bool _filling = false;
  final _names = FarNames();

  /// The nodes the far view draws, kept while the canvas is the same.
  List<CanvasNode> _farCards = const [], _farGroups = const [];

  /// How many cards a frame builds coming back from far.
  static const _perFrame = 12;

  static _Stage _stageOf(double scale) => switch (FarView.at(scale)) {
    0 => _Stage.cards,
    1 => _Stage.names,
    _ => _Stage.both,
  };

  void _sortFar() {
    _farCards = [
      for (final n in widget.doc.nodes)
        if (n.isCard && FarView.names(n)) n,
    ];
    _farGroups = [
      for (final n in widget.doc.nodes)
        if (n.isGroup && !n.isInk) n,
    ];
  }

  /// Works out [_built] for the nodes near the view and the zoom.
  void _build() {
    final doc = widget.doc;
    if (_stage == _Stage.names) {
      _filling = true;
      // Pictures stay, and web pages already loaded: they would load again.
      final next = {
        for (final n in doc.nodes)
          if (_near.contains(n.id) && n.isCard)
            if (!FarView.names(n) || (n.content is LinkContent && _built.contains(n.id))) n.id,
      };
      if (!setEquals(next, _built)) _built = next;
      return;
    }
    if (!_filling) {
      _built = _near;
      return;
    }
    final next = _built.intersection(_near);
    var room = _perFrame;
    for (final n in doc.nodes) {
      if (room == 0) break;
      if (n.isCard && _near.contains(n.id) && next.add(n.id)) room--;
    }
    _built = next;
    if (room > 0) {
      _filling = false;
      _built = _near;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _filling && _stage != _Stage.names) setState(_build);
    });
  }

  /// Each card's widget while its node is the same object (a drag moves a few; the others
  /// aren't rebuilt).
  final _cards = Expando<(CanvasPalette, Widget)>();

  Widget _card(CanvasNode n) {
    final palette = widget.palette;
    if (_cards[n] case (final p, final w) when p == palette) return w;
    Widget w = RepaintBoundary(
      child: CanvasCard(
        node: n,
        palette: palette,
        viewport: widget.viewport,
        opens: widget.opens,
        page: n.content is LinkContent ? widget.pages?.of(n.id) : null,
        recordings: widget.recordings,
        overflow: widget.overflow,
      ),
    );
    // Typed during a recording: as faint as its strokes while it plays.
    if ((widget.recordings, n.recorded) case (final r?, final at?)) {
      w = ListenableBuilder(
        listenable: r.frames,
        builder: (_, child) {
          final strength = r.strength(at);
          return strength >= 1 ? child! : Opacity(opacity: strength, child: child);
        },
        child: w,
      );
    }
    _cards[n] = (palette, w);
    return w;
  }

  @override
  void initState() {
    super.initState();
    _sortFar();
    _build();
    widget.viewport.addListener(_moved);
  }

  @override
  void didUpdateWidget(BoardWorld old) {
    super.didUpdateWidget(old);
    if (old.viewport != widget.viewport) {
      old.viewport.removeListener(_moved);
      widget.viewport.addListener(_moved);
    }
    if (!identical(old.doc, widget.doc)) _sortFar();
    _near = _nearView();
    _stage = _stageOf(widget.viewport.scale);
    _build();
  }

  @override
  void dispose() {
    _names.dispose();
    widget.viewport.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final near = _nearView(), stage = _stageOf(widget.viewport.scale);
    if (stage == _stage && setEquals(near, _near)) return;
    setState(() {
      _near = near;
      _stage = stage;
      _build();
    });
  }

  /// Nodes within half a view of what is on screen (so a pan rarely builds a card in view).
  Set<String> _nearView() {
    final view = widget.viewport.visibleWorld(widget.size);
    final area = view.inflate(view.longestSide / 2);
    return {
      for (final n in widget.doc.nodes)
        if (!n.isInk && area.overlaps(_rect(widget.overflow?.frameOf(n) ?? n.frame))) n.id,
    };
  }

  bool _inFront(CanvasNode n) => widget.overflow?.isInFront(n.id) ?? false;

  /// Card [n] in its frame, or as tall as its text (More): it grows and shrinks there.
  Widget _place(CanvasNode n) {
    final overflow = widget.overflow;
    if (overflow == null || n.content is! TextContent) {
      return _at(n.frame, key: ValueKey(n.id), child: _card(n));
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(n.id),
      tween: Tween(end: overflow.extraOf(n)),
      duration: moreDuration(context),
      curve: Motion.ease,
      onEnd: () => overflow.closed(n.id),
      builder: (_, extra, card) {
        final f = n.frame;
        return Positioned(left: f.left, top: f.top, width: f.width, height: f.height + extra, child: card!);
      },
      child: _card(n),
    );
  }

  static Rect _rect(CanvasRect r) => Rect.fromLTWH(r.left, r.top, r.width, r.height);

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc, palette = widget.palette;
    final label = DefaultTextStyle.of(context).style.merge(context.text.sm);
    final hidden = widget.hidden?.call(widget.viewport.scale), radius = context.theme.style.borderRadius;
    Widget far(List<CanvasNode> nodes, BorderRadius radius, FontWeight weight) => Positioned.fill(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: FarLayer(
            nodes: nodes,
            names: _names,
            viewport: widget.viewport,
            view: widget.size,
            palette: palette,
            style: label.copyWith(fontWeight: weight),
            radius: radius.topLeft,
            built: _built,
          ),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final n in doc.nodes)
          if (_stage != _Stage.names && n.isGroup && !n.isInk && _near.contains(n.id))
            _at(n.frame, key: ValueKey('group-${n.id}'), child: _GroupFrame(n, palette, widget.viewport)),
        if (_stage != _Stage.cards) far(_farGroups, radius.lg, FontWeight.w600),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: EdgeLayer(
                doc: doc,
                labels: _stage != _Stage.names,
                palette: palette,
                labelStyle: label.copyWith(color: palette.dim),
                textDirection: Directionality.of(context),
              ),
            ),
          ),
        ),
        for (final n in doc.nodes)
          if (n.isCard && _built.contains(n.id) && n.id != hidden)
            if (!_inFront(n)) _place(n),
        for (final n in doc.nodes)
          if (n.isCard && _built.contains(n.id) && n.id != hidden)
            if (_inFront(n)) _place(n),
        if (_stage != _Stage.cards || _filling) far(_farCards, radius.md, FontWeight.w500),
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: InkLayer(
                drawings: [
                  for (final n in doc.nodes)
                    if (n.isInk) n,
                ],
                palette: palette,
                playback: widget.recordings,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// How long a card takes to grow to all its text and back, its More with it.
Duration moreDuration(BuildContext context) => context.motion(Motion.move);

/// What of the cards and their names the zoom shows.
enum _Stage { cards, both, names }

/// [child] over [frame].
Widget _at(CanvasRect frame, {required Key key, required Widget child}) => Positioned(
  key: key,
  left: frame.left,
  top: frame.top,
  width: frame.width,
  height: frame.height,
  child: child,
);

/// A group's frame: its color (or the line color) as a thin outline over a faint fill, its
/// name in a title strip ([CardStrip], no ↗) that grows up from the frame's top, so it covers
/// nothing inside; one outline around both.
class _GroupFrame extends StatelessWidget {
  const _GroupFrame(this.node, this.palette, this.viewport);

  final CanvasNode node;
  final CanvasPalette palette;
  final BoardViewport viewport;

  @override
  Widget build(BuildContext context) {
    final own = palette.color(node.color), color = own ?? palette.line;
    final radius = context.theme.style.borderRadius.lg;
    return ListenableBuilder(
      listenable: viewport,
      builder: (context, child) {
        final height = StripGeometry.drawn(node, viewport.scale).height;
        return OverflowBox(
          alignment: Alignment.bottomCenter,
          minHeight: height,
          maxHeight: height,
          child: Opacity(opacity: 1 - FarView.at(viewport.scale), child: child),
        );
      },
      child: Container(
        decoration: BoxDecoration(color: color.withValues(alpha: 0.06), borderRadius: radius),
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.5), width: CanvasPalette.cardBorderWidth),
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: CardStrip(
            node: node,
            viewport: viewport,
            palette: palette,
            color: own,
            opens: false,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
