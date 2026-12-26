import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:super_sliver_list/super_sliver_list.dart' show ListController;

import '../../design/design.dart' show ScrollGlide;
import '../model/editor_doc.dart';
import 'anchored_sliver.dart';
import 'block_hits.dart';
import 'block_line.dart';
import 'edge_scroller.dart';
import 'editor_page.dart';

/// Where the note's blocks are on the screen, and what brings one into view: the lines built now, the
/// page's scroll, the block kept in its place while the page around it changes.
class EditorSight {
  EditorSight(TickerProvider vsync, {required this.doc, required this.scroll}) {
    _edges = EdgeScroller(vsync: vsync, controller: scroll(), viewport: () => viewport);
  }

  /// The note and its scroll as they are now (the editor may be given others).
  final EditorDoc Function() doc;
  final ScrollController Function() scroll;

  final list = ListController();
  final anchor = ScrollAnchor();
  final sliverKey = GlobalKey();
  final scrollKey = GlobalKey();
  final _lines = <int, BlockLineState>{};
  late final EdgeScroller _edges;

  /// The last build's page: whether a header came before the blocks, the top inset the text started
  /// under, the window's width ([keepPlace]).
  ({bool header, double inset, double width})? _page;

  void dispose() {
    _edges.dispose();
    list.dispose();
  }

  // MARK: The lines

  Iterable<BlockLineState> get lines => _lines.values;

  void register(int id, BlockLineState line) => _lines[id] = line;

  void unregister(int id, BlockLineState line) {
    if (_lines[id] == line) _lines.remove(id);
  }

  /// The line block [id] is drawn by; null while it isn't built.
  BlockLineState? line(int id) => _lines[id];

  BlockLineState? lineAt(int offset) => _lines[doc().blockAt(offset).id];

  /// Block [id]'s place on the screen; null while it isn't built.
  Rect? bounds(int id) {
    final box = _lines[id]?.box;
    if (box == null || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
  }

  /// The note offset under a global point (the nearest block on screen).
  int? offsetAt(Offset global) => offsetAmong(lines, global);

  /// The task whose box is under a global point.
  int? taskAt(Offset global) => taskAmong(lines, global);

  /// The first block in view.
  int? get firstVisible => list.isAttached ? list.visibleRange?.$1 : null;

  // MARK: The page's scroll

  RenderBox? get viewport => scrollKey.currentContext?.findRenderObject() as RenderBox?;

  RenderSliver? get _sliver => switch (sliverKey.currentContext?.findRenderObject()) {
    final RenderSliver sliver => sliver,
    _ => null,
  };

  void autoScroll(Offset point, VoidCallback onTick) => _edges.update(point, onTick);

  void stopAutoScroll() => _edges.stop();

  /// Scrolls to the block [offset] is in, [alignment] down the page.
  void jumpTo(int offset, {double alignment = 0.3}) =>
      list.jumpToItem(index: doc().blockIndexAt(offset), scrollController: scroll(), alignment: alignment);

  /// Scrolls by a page as a list does, less what [covered] hides of it; false where there is no more.
  bool page(bool forward, {double covered = 0, bool smooth = false}) {
    if (!scroll().hasClients) return false;
    final p = scroll().position, by = 0.8 * (p.viewportDimension - covered);
    final to = (p.pixels + (forward ? by : -by)).clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((to - p.pixels).abs() < 1) return false;
    p.moveTo(to, duration: smooth ? const Duration(milliseconds: 100) : null, curve: Curves.easeInOut);
    return true;
  }

  /// To the note's start or end.
  void toEdge(bool forward) {
    if (forward) return jumpTo(doc().text.length, alignment: 1);
    if (scroll().hasClients) scroll().jumpTo(scroll().position.minScrollExtent);
  }

  /// Scrolls so that [offset]'s place is in view, [margin] from the edges and clear of the
  /// [bottomInset]; [jump] when its block isn't built (else [jumpTo]).
  void reveal(int offset, {required double margin, required double bottomInset, VoidCallback? jump}) {
    final box = viewport;
    if (box == null || !scroll().hasClients) return;
    revealCaret(
      box,
      scroll(),
      lineAt(offset)?.caretRect(offset),
      margin: margin,
      bottomInset: bottomInset,
      jump: jump ?? () => jumpTo(offset),
    );
  }

  /// Brings [offset]'s line to the middle of the page but for its [top] and [bottom], as near as the page's
  /// ends let it. False when its block isn't built.
  bool centre(int offset, {required double top, required double bottom, required Duration over}) {
    final box = viewport, line = lineAt(offset)?.caretRect(offset);
    if (box == null || line == null || !scroll().hasClients) return false;
    final position = scroll().position, start = box.localToGlobal(Offset.zero).dy + top;
    final middle = start + math.max(0, box.size.height - top - bottom) / 2;
    final to = (position.pixels + line.center.dy - middle).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((to - position.pixels).abs() >= 1) unawaited(position.glideTo(to, over));
    return true;
  }

  // MARK: Keeping a block's place

  /// Block [id] stays where it is on the screen for the next frames, while blocks change height.
  void pin(int id) {
    final box = _lines[id]?.box, sliver = _sliver;
    if (box != null && sliver != null) anchor.pin(box, sliver, () => _lines[id]?.box);
  }

  /// Call from build. The block first in view stays where it is when the page around the note changes
  /// ([ScrollAnchor.keep]): a fold or an unfold of the Duo swaps a phone's page, its title above the
  /// blocks, for a regular one without it, and the scroll offset alone would point elsewhere.
  void keepPlace({required bool header, required double inset, required double width}) {
    final page = (header: header, inset: inset, width: width), last = _page, sliver = _sliver;
    _page = page;
    if (last == null || last == page || sliver == null) return;
    // At the note's top, the page stays at its top (a phone's title comes in view).
    if (!scroll().hasClients || scroll().position.pixels <= 0.5) return;
    anchor.keep([for (final line in lines) ?line.box], sliver, below: last.inset, shift: inset - last.inset);
  }
}
