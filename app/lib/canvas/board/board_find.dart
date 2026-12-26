import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../surface/board_viewport.dart';
import '../../surface/viewport_glide.dart';
import '../../workspace/found_pop.dart';
import '../../workspace/page_find.dart';
import '../cards/card_strip.dart' show StripGeometry;
import '../document/canvas_document.dart';
import 'board_reveal.dart';
import 'board_selection.dart';
import 'edge_layer.dart';

/// A match of the page's find on a board: a card or a group (`edge` false), or an arrow's
/// label.
typedef BoardMatch = ({String id, bool edge});

/// The matches and the one shown (−1: none), for [FoundRings].
typedef BoardFound = ({List<BoardMatch> matches, int current});

/// The board's side of find in this page: the cards whose text has [pageFind]'s text (a text card's
/// text, a file card's name and a note card's note, a web card's address, a group's label, a drawing's
/// handwriting as read) and the arrows whose label has it, in reading order (top to bottom, then left
/// to right), a card counting once. Stepping to one glides the board to it (centered, at the same zoom
/// unless it doesn't fit or its text is too small to read); a small jump of its ring shows which it
/// is. [FoundRings] rings them.
mixin BoardFind<T extends StatefulWidget> on State<T>, TickerProvider {
  CanvasDocument get document;
  BoardState get board;
  BoardViewport get viewport;
  ViewportGlide get glide;
  Size get boardSize;
  Rect visibleBoard();
  PageFind? get pageFind;

  /// A note card's note, as text; null: notes aren't searched.
  Future<String?> Function(VaultPath path)? get readNote;

  /// How an arrow's label is drawn, for its box (as at the last build).
  TextStyle get arrowLabelStyle;
  TextDirection get arrowLabelDirection;

  /// What [FoundRings] paints.
  final found = ValueNotifier<BoardFound>((matches: const [], current: -1));

  /// The one shown grows with it.
  late final foundPop = FoundPop(this);

  String _query = '';
  int _moves = 0;
  CanvasDoc? _searched;

  final _notes = <String, String>{};
  bool _reading = false;

  void attachFind(PageFind? old) {
    old?.removeListener(_findChanged);
    _query = '';
    found.value = (matches: const [], current: -1);
    _moves = pageFind?.moves ?? 0;
    pageFind?.addListener(_findChanged);
    _findChanged();
  }

  void detachFind() {
    pageFind?.removeListener(_findChanged);
    found.dispose();
    foundPop.dispose();
  }

  void _findChanged() {
    final find = pageFind;
    if (find == null || !mounted) return;
    if (find.isOpen) _readNotes();
    final query = find.isOpen ? find.query.trim() : '';
    if (query != _query) {
      _query = query;
      final matches = _search(query);
      found.value = (matches: matches, current: -1);
      final first = matches.indexWhere(_onScreen);
      // It calls back here with the match to show.
      find.found(find.query, matches.length, current: math.max(0, first));
      return;
    }
    final matches = found.value.matches;
    final current = matches.isEmpty ? -1 : find.current.clamp(-1, matches.length - 1);
    final moved = find.moves != _moves;
    _moves = find.moves;
    if (current != found.value.current) found.value = (matches: matches, current: current);
    if (moved && current >= 0) {
      foundPop.play(still: context.reduceMotion);
      _show(matches[current]);
    }
  }

  /// The board changed (an edit, an undo, a sync): the matches are looked for again, the one
  /// shown kept when it still matches.
  void findDocumentChanged() {
    if (_query.isEmpty || identical(_searched, document.doc)) return;
    _refresh();
  }

  void _refresh() {
    final find = pageFind;
    if (find == null || _query.isEmpty) return;
    final was = found.value;
    final shown = was.current >= 0 && was.current < was.matches.length ? was.matches[was.current] : null;
    final matches = _search(_query);
    final at = shown == null ? -1 : matches.indexOf(shown);
    found.value = (matches: matches, current: -1);
    find.found(find.query, matches.length, current: math.max(0, at), reveal: false);
  }

  /// The notes on the board, read once while the bar is open; the matches are looked for again
  /// when they're in.
  void _readNotes() {
    final read = readNote, doc = document.doc;
    if (read == null || doc == null || _reading) return;
    final paths = {
      for (final node in doc.nodes)
        if (node.content case FileContent(:final path) when path.endsWith('.md') && !_notes.containsKey(path))
          path,
    };
    if (paths.isEmpty) return;
    _reading = true;
    unawaited(
      Future.wait([
        for (final path in paths)
          read(
            VaultPath(path),
          ).then((text) => _notes[path] = _body(text ?? '')).catchError((_) => _notes[path] = ''),
      ]).whenComplete(() {
        _reading = false;
        if (mounted) _refresh();
      }),
    );
  }

  /// A note's text without its properties.
  static String _body(String text) {
    if (!text.startsWith('---')) return text;
    final end = text.indexOf('\n---', 3);
    return end < 0 ? text : text.substring(end + 4);
  }

  List<BoardMatch> _search(String query) {
    final doc = _searched = document.doc;
    if (doc == null || query.isEmpty) return const [];
    bool has(Iterable<String?> texts) => texts.nonNulls.any((text) => findAll(text, query).isNotEmpty);

    final placed = <(BoardMatch, Offset)>[];
    for (final node in doc.nodes) {
      final f = node.frame;
      final hit = switch (node.content) {
        TextContent(:final text) => has([text]),
        FileContent(:final path) => has([itemTitle(VaultPath(path)), _notes[path]]),
        LinkContent(:final url) => has([url]),
        GroupContent(:final label) => has([label]),
        InkContent(:final drawing) => has([drawing.text]),
        UnknownContent() => false,
      };
      if (hit) placed.add(((id: node.id, edge: false), Offset(f.left, f.top)));
    }
    for (final edge in doc.edges) {
      final hit = has([edge.label]), route = hit ? doc.routeFor(edge) : null;
      if (route == null) continue;
      placed.add(((id: edge.id, edge: true), Offset(route.middle.x, route.middle.y)));
    }
    placed.sort((a, b) {
      final byTop = a.$2.dy.compareTo(b.$2.dy);
      return byTop != 0 ? byTop : a.$2.dx.compareTo(b.$2.dx);
    });
    return [for (final (match, _) in placed) match];
  }

  /// Where [match] is, in canvas points; null once it's gone.
  Rect? matchRect(BoardMatch match) {
    final doc = document.doc;
    if (doc == null) return null;
    if (!match.edge) {
      final node = doc.node(match.id);
      if (node == null) return null;
      final f = node.isGroup ? StripGeometry.drawn(node, viewport.scale) : board.overflow.frameOf(node);
      return Rect.fromLTWH(f.left, f.top, f.width, f.height);
    }
    final edge = doc.edge(match.id);
    final route = edge == null ? null : doc.routeFor(edge);
    final label = edge?.label;
    if (route == null || label == null) return null;
    final text = EdgeLayer.labelText(label, arrowLabelStyle, arrowLabelDirection);
    final box = EdgeLayer.labelBox(text, route.middle);
    text.dispose();
    return box;
  }

  /// Whether the shown [match] is filled as well as ringed: not a group (its fill would tint
  /// the cards in it).
  bool fillsMatch(BoardMatch match) => match.edge || !(document.doc?.node(match.id)?.isGroup ?? false);

  bool _onScreen(BoardMatch match) {
    final r = matchRect(match);
    return r != null && visibleBoard().overlaps(_screen(r));
  }

  Rect _screen(Rect world) =>
      Rect.fromPoints(viewport.toScreen(world.topLeft), viewport.toScreen(world.bottomRight));

  /// Glides to [match]: centered in the part of the board not under the keyboard, at the same
  /// zoom unless it doesn't fit (zoomed out to fit) or a card's text is too small to read
  /// (zoomed in, at most to 100 %).
  void _show(BoardMatch match) {
    final rect = matchRect(match);
    if (rect == null || boardSize.isEmpty || rect.isEmpty) return;
    final inner = const EdgeInsets.all(32).deflateRect(visibleBoard());
    if (inner.isEmpty) return;
    final now = glide.destination;
    final fit = math.min(inner.width / rect.width, inner.height / rect.height);
    final text = context.tokens.editor.body.fontSize ?? 16;
    var scale = now.scale;
    final tiny = text * scale < tinyText;
    if (rect.width * scale > inner.width || rect.height * scale > inner.height) {
      scale = fit;
    } else if (tiny) {
      scale = math.min(1.0, fit);
    }
    glide.to((scale: scale, offset: inner.center - rect.center * scale));
  }
}

/// The find's matches on the board, in screen space (constant widths at any zoom): a ring
/// around each, the one shown ringed stronger and filled (a group only ringed: [filled]).
class FoundRings extends CustomPainter {
  FoundRings({
    required this.found,
    required this.viewport,
    required this.rectOf,
    required this.filled,
    required this.color,
    required this.currentColor,
    required this.pop,
    this.corner = const Radius.circular(10),
  }) : super(repaint: Listenable.merge([found, viewport, pop]));

  final ValueNotifier<BoardFound> found;
  final BoardViewport viewport;
  final Rect? Function(BoardMatch match) rectOf;
  final bool Function(BoardMatch match) filled;
  final Color color, currentColor;

  /// How far the one shown has grown (`FoundPop.value`).
  final Animation<double> pop;

  /// A ring's corner (the theme's roundness).
  final Radius corner;

  @override
  void paint(Canvas canvas, Size size) {
    final (:matches, :current) = found.value;
    for (final (i, match) in matches.indexed) {
      final world = rectOf(match);
      if (world == null) continue;
      final rect = Rect.fromPoints(
        viewport.toScreen(world.topLeft),
        viewport.toScreen(world.bottomRight),
      ).inflate(i == current ? 6 + 12 * pop.value : 5);
      final ring = RRect.fromRectAndRadius(rect, corner);
      final shown = i == current;
      if (shown && filled(match)) {
        canvas.drawRRect(ring, Paint()..color = currentColor.withValues(alpha: 0.24));
      }
      canvas.drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = shown ? 5 : 2
          ..color = shown ? currentColor : color.withValues(alpha: 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(FoundRings old) =>
      old.color != color || old.currentColor != currentColor || old.corner != corner;
}
