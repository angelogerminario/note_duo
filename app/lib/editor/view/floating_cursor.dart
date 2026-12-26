import 'dart:async';

import 'package:duo_ui/duo_ui.dart' show Motion;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../model/editor_doc.dart';
import '../model/text_sel.dart';
import 'editor_styles.dart';

/// What the floating cursor needs from the editor.
abstract interface class FloatingHost {
  EditorDoc get doc;
  RenderBox? get viewport;
  Rect? caretRect(int offset);
  int? offsetAtGlobal(Offset global);
  void select(TextSel selection, {bool reveal});
  void autoScroll(Offset point, VoidCallback onTick);
  void stopAutoScroll();

  /// The floating caret moved or appeared: rebuild.
  void floatingChanged();
  void restartBlink();
}

/// The spacebar trackpad (iOS floating cursor, internal EDITOR §4): a floating caret follows the
/// finger smoothly while the real caret snaps to text (drawn dim); at the end the floating one
/// glides onto it.
class FloatingCursor {
  FloatingCursor(this.host);

  final FloatingHost host;

  static const _settle = Duration(milliseconds: 160);
  static const _glide = Motion.move;

  Offset? _anchor; // trackpad origin: anchor + offset = where the floating caret wants to be
  Offset? _floating; // global centre of the floating caret
  bool _settling = false; // gliding onto the real caret after the trackpad ends
  Timer? _timer;

  /// Whether the floating caret is shown (the real one is drawn as a ghost meanwhile).
  bool get active => _floating != null;

  void dispose() => _timer?.cancel();

  void update(RawFloatingCursorPoint point, {required double sidePadding}) {
    switch (point.state) {
      case FloatingCursorDragState.Start:
        final centre = host.caretRect(host.doc.selection.head)?.center;
        _anchor = centre;
        _floating = centre;
        _settling = false;
        host.floatingChanged();
      case FloatingCursorDragState.Update:
        final anchor = _anchor;
        final delta = point.offset;
        if (anchor == null || delta == null) return;
        final wanted = anchor + delta;
        final bounded = _bound(wanted, sidePadding);
        // Past an edge the anchor moves along, so moving back responds at once (UITextView).
        _anchor = anchor + (bounded - wanted);
        _floating = bounded;
        _place();
        host.autoScroll(bounded, _place);
      case FloatingCursorDragState.End:
        host.stopAutoScroll();
        _anchor = null;
        if (_floating == null) return;
        _settling = true;
        host.floatingChanged();
        _timer?.cancel();
        _timer = Timer(_settle, () {
          if (!_settling) return;
          _floating = null;
          _settling = false;
          host.floatingChanged();
          host.restartBlink();
        });
    }
  }

  /// Puts the real caret on the text under the floating caret.
  void _place() {
    final f = _floating;
    if (f == null) return;
    final s = host.doc.selection;
    final offset = host.offsetAtGlobal(f);
    if (offset != null && offset != s.head || !s.isCollapsed) {
      host.select(TextSel.collapsed(offset ?? s.head), reveal: false);
    } else {
      host.floatingChanged();
    }
  }

  /// Keeps the floating caret over the text area.
  Offset _bound(Offset p, double side) {
    final box = host.viewport;
    if (box == null || !box.hasSize) return p;
    final origin = box.localToGlobal(Offset.zero);
    final half = (host.caretRect(host.doc.selection.head)?.height ?? 24) / 2;
    return Offset(
      p.dx.clamp(origin.dx + side, origin.dx + box.size.width - side),
      p.dy.clamp(origin.dy + half, origin.dy + box.size.height - half),
    );
  }

  /// The floating caret, in the editor's overlay; null when it isn't shown.
  Widget? build(BuildContext context, EditorStyles e) {
    final floating = _floating;
    if (floating == null) return null;
    final caret = host.caretRect(host.doc.selection.head);
    final height = caret?.height ?? e.lineHeight(e.body, MediaQuery.textScalerOf(context));
    final target = _settling && caret != null ? caret.center : floating;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final local = overlay == null || !overlay.hasSize ? target : overlay.globalToLocal(target);
    final width = e.caretWidth * 1.5;
    return AnimatedPositioned(
      duration: _settling ? _glide : Duration.zero,
      curve: Curves.easeOut,
      left: local.dx - width / 2,
      top: local.dy - height / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: e.accent,
            borderRadius: BorderRadius.circular(width / 2),
            boxShadow: [BoxShadow(color: e.shadow, blurRadius: e.gap / 2, offset: Offset(0, e.gap / 8))],
          ),
        ),
      ),
    );
  }
}
