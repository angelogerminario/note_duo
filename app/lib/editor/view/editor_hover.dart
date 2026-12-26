import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../model/editor_link.dart';
import 'block_line.dart';
import 'editor_gestures.dart';
import 'link_host.dart';
import 'link_menu.dart';
import 'note_editor.dart';

/// The mouse over the note: a text cursor, the hand on what a click opens or sets (a link, a
/// task's box, a callout's chevron), a line under a link; resting on a link to a note, the start
/// of that note on a card beside it, until the mouse leaves the link.
mixin EditorHover on State<NoteEditor> implements GestureHost, LineHost {
  Iterable<BlockLineState> get lineViews;
  Rect? caretRect(int offset);

  final _cursor = ValueNotifier<MouseCursor>(SystemMouseCursors.text);
  EditorLink? _link;
  int? _linkBlock;
  Timer? _rest;
  ({LinkPreview preview, Rect at})? _peek;

  /// How long the mouse rests on a link before its note shows.
  static const _restTime = Duration(milliseconds: 500);

  /// [child] (the page), following the mouse over it.
  Widget hoverArea(Widget child) => ValueListenableBuilder(
    valueListenable: _cursor,
    builder: (context, cursor, child) => MouseRegion(
      cursor: cursor,
      onHover: (e) => _hover(e.position),
      onExit: (_) => leaveLink(),
      child: child,
    ),
    child: Listener(onPointerDown: (_) => leaveLink(), child: child),
  );

  void _hover(Offset at) {
    final link = linkAt(at);
    _cursor.value = link != null || foldAt(at) != null || (canEdit && taskAt(at) != null)
        ? SystemMouseCursors.click
        : SystemMouseCursors.text;
    if (link?.from == _link?.from && link?.to == _link?.to) return;
    leaveLink();
    if (link == null) return;
    _link = link;
    _linkBlock = doc.blockAt(link.from).id;
    _view(_linkBlock)?.hover(link);
    // Only a note that is there has something to show; this one is on the page.
    if (link.target case WikiLinkTarget(:final target) when target.target.isNotEmpty) {
      if (!isMissing(link.target)) _rest = Timer(_restTime, () => unawaited(_show(link)));
    }
  }

  BlockLineState? _view(int? block) {
    for (final view in lineViews) {
      if (view.block.id == block) return view;
    }
    return null;
  }

  Future<void> _show(EditorLink link) async {
    final preview = await widget.links?.preview(link.target);
    if (!mounted || !identical(link, _link) || preview == null || preview.text == null) return;
    final from = caretRect(link.from), to = caretRect(link.to);
    if (from == null || to == null) return;
    setState(() => _peek = (preview: preview, at: from.top == to.top ? from.expandToInclude(to) : to));
  }

  /// The mouse is off its link, or the page moved or changed under it.
  void leaveLink() {
    _rest?.cancel();
    if (_link == null) return;
    _link = null;
    _view(_linkBlock)?.hover(null);
    if (_peek != null) setState(() => _peek = null);
  }

  /// The page scrolled (it may, while it is laid out).
  void pageScrolled() {
    if (_link == null) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase != SchedulerPhase.persistentCallbacks) return leaveLink();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) leaveLink();
    });
  }

  /// The start of the note under the mouse: a card beside its link, under or over it where there
  /// is no room. The mouse goes through it.
  Widget? linkPeek(BuildContext context) {
    final peek = _peek, links = widget.links;
    if (peek == null || links == null) return null;
    final space = Overlay.of(context).context.findRenderObject();
    if (space is! RenderBox) return null;
    final gap = context.tokens.gap;
    final link = space.globalToLocal(peek.at.topLeft) & peek.at.size;
    final room = space.size, width = math.min(gap * 38, room.width - gap * 2);
    final beside = link.right + gap * 3 + width <= room.width - gap;
    final left = beside ? link.right + gap * 3 : link.left.clamp(gap, room.width - gap - width);
    // From its top down when that is the roomier way, else from its bottom up.
    final down = link.center.dy < room.height * 0.6;
    final edge = gap * (beside ? -1.5 : 0.5);
    return Positioned(
      key: const Key('link-peek'),
      left: left,
      width: width,
      top: down ? math.max(gap, beside ? link.top + edge : link.bottom + edge) : null,
      bottom: down ? null : math.max(gap, room.height - (beside ? link.bottom - edge : link.top - edge)),
      child: IgnorePointer(
        child: Appear(
          comes: true,
          alignment: Alignment.topLeft,
          child: FCard(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gap * 2, vertical: gap * 1.75),
              child: LinkPreviewView(preview: peek.preview, peek: links.embed),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _rest?.cancel();
    _cursor.dispose();
    super.dispose();
  }
}
