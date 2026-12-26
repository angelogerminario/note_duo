import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../editor_scope.dart';
import 'editor_bar.dart';
import 'insert_panel.dart';
import 'note_strip.dart';
import 'phone_toolbar.dart';

/// The window's keyboard and safe area, as the screen has them: a note's own [MediaQuery]
/// may have had its padding taken by the panes around it.
({double keyboard, EdgeInsets safeArea, Size size}) _screen(BuildContext context) {
  // Rebuilt with the window: the keyboard, a rotation, a resize.
  MediaQuery.viewInsetsOf(context);
  MediaQuery.sizeOf(context);
  final view = View.of(context);
  final ratio = view.devicePixelRatio;
  return (
    keyboard: view.viewInsets.bottom / ratio,
    safeArea: EdgeInsets.fromViewPadding(view.padding, ratio),
    size: view.physicalSize / ratio,
  );
}

/// How much of the screen's bottom the keyboard and a phone's toolbar floating over it cover while a note
/// is edited (the caret is kept above it). [panel]: the Insert panel's height. In a wide window the
/// toolbar is at the top.
double toolbarCover(BuildContext context, {double panel = 0}) {
  final screen = _screen(context);
  if (NoteStrip.fits(context)) return math.max(screen.keyboard, screen.safeArea.bottom);
  final floor = math.max(math.max(screen.keyboard, panel), screen.safeArea.bottom);
  return floor + toolbarEdges(context).bottom;
}

/// What the toolbar takes of a canvas's board while a card is typed in: at its top in a wide window, at
/// its bottom on a phone; nothing while it is hidden.
({double top, double bottom}) toolbarEdges(BuildContext context) => !EditorScope.showsToolbar(context)
    ? (top: 0, bottom: 0)
    : NoteStrip.fits(context)
    ? (top: NoteStrip.height, bottom: 0)
    : (top: 0, bottom: PhoneToolbar.height + PhoneToolbar.lift);

/// Puts on screen, in the root overlay, the toolbar that isn't in the note's own page, while [visible]:
/// a phone's ([PhoneToolbar] and the Insert panel), floating over the keyboard, the home indicator or the
/// bottom of the nearest [ToolbarArea] (a canvas's board, not the card being edited); and in a wide window
/// the strip of a canvas's card ([card]), across the top of the board. Not while
/// [child] is covered or offstage (no tickers: the vault lock's cover).
class ToolbarLayer extends StatefulWidget {
  const ToolbarLayer({
    super.key,
    required this.visible,
    required this.card,
    required this.bar,
    required this.child,
  });

  final bool visible, card;
  final EditorBar bar;
  final Widget child;

  @override
  State<ToolbarLayer> createState() => _ToolbarLayerState();
}

class _ToolbarLayerState extends State<ToolbarLayer> {
  final _portal = OverlayPortalController()..show();
  Rect? _area; // on screen: the canvas's board, or the note
  FloatingBars? _bars; // where the toolbar tells menus its place (they keep above it)

  // Made once: they listen to the bar themselves, and the keyboard's rise builds none of them.
  late Widget _phone, _panel;

  @override
  void initState() {
    super.initState();
    _make();
  }

  void _make() {
    _phone = Center(heightFactor: 1, child: PhoneToolbar(bar: widget.bar));
    _panel = InsertPanel(bar: widget.bar);
  }

  @override
  void didUpdateWidget(ToolbarLayer old) {
    super.didUpdateWidget(old);
    if (old.bar != widget.bar) _make();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bars = FloatingBars.of(context);
    if (bars != _bars) _bars?.put(this, null);
    _bars = bars;
  }

  @override
  void dispose() {
    _bars?.put(this, null);
    super.dispose();
  }

  void _measure() {
    if (!mounted) return;
    final area = ToolbarArea.of(context) ?? _own(), old = _area;
    if (area == null) return;
    if (old == null ||
        (area.left - old.left).abs() > 0.5 ||
        (area.right - old.right).abs() > 0.5 ||
        (area.top - old.top).abs() > 0.5 ||
        (area.bottom - old.bottom).abs() > 0.5) {
      setState(() => _area = area);
    }
  }

  Rect? _own() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
  }

  @override
  Widget build(BuildContext context) {
    // Only on the focused side of two (ActiveSide).
    final visible = widget.visible && ActiveSide.of(context) && TickerMode.valuesOf(context).enabled;
    if (visible) WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    // Always the portal: the note's subtree keeps its place when the toolbar comes and goes.
    return OverlayPortal(
      controller: _portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context) {
        final shown = visible && _area != null && EditorScope.showsToolbar(context);
        if (NoteStrip.fits(context)) {
          _bars?.put(this, null);
          return widget.card ? _onBoard(context, shown) : const SizedBox.shrink();
        }
        return _onKeyboard(context, shown);
      },
      child: widget.child,
    );
  }

  /// A card's strip across the board's top.
  Widget _onBoard(BuildContext context, bool shown) {
    final area = _area ?? Rect.zero, top = math.max(0.0, _screen(context).safeArea.top - area.top);
    // An overlay of its own, as for the phone's: a button's tooltip (forui's, on hover) paints over it.
    return Overlay.wrap(
      child: Stack(
        children: [
          Positioned(
            left: area.left,
            width: area.width,
            top: area.top,
            child: _Shown(
              shown: shown,
              child: NoteStrip(bar: widget.bar, top: top),
            ),
          ),
        ],
      ),
    );
  }

  /// A phone's pill: over the keyboard or the Insert panel, else over the home indicator or its area's
  /// bottom.
  Widget _onKeyboard(BuildContext context, bool shown) {
    final screen = _screen(context), swap = widget.bar.swap, area = _area;
    final panel = shown ? swap.height : 0.0;
    // Under the keyboard the panel comes and goes unseen; without one it rises and sinks.
    final covered = screen.keyboard > 0 && screen.keyboard >= math.max(panel, 1) - 1;
    final under = math.max(0.0, screen.size.height - (area?.bottom ?? screen.size.height));
    return Overlay.wrap(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: panel),
        duration: covered ? Duration.zero : context.motion(Motion.sheet),
        curve: Motion.ease,
        builder: (context, panel, pill) {
          final floor = [screen.keyboard, screen.safeArea.bottom, under, panel].reduce(math.max);
          final left = area?.left ?? 0.0, width = area?.width ?? screen.size.width;
          final bottom = floor + PhoneToolbar.lift;
          _bars?.put(
            this,
            shown
                ? Rect.fromLTWH(
                    left,
                    screen.size.height - bottom - PhoneToolbar.height,
                    width,
                    PhoneToolbar.height,
                  )
                : null,
          );
          final whole = math.max(panel, shown ? swap.height : 0.0);
          return Stack(
            children: [
              if (panel > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: panel,
                  child: ClipRect(
                    // As it goes down it is cut, not squeezed.
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: whole,
                      maxHeight: whole,
                      child: IgnorePointer(ignoring: !swap.open, child: _panel),
                    ),
                  ),
                ),
              Positioned(left: left, width: width, bottom: bottom, child: pill!),
            ],
          );
        },
        // Kept while it leaves: it rides down with the keyboard as it goes.
        child: MorphPresence(visible: shown, child: _phone),
      ),
    );
  }
}

/// [child] while [shown], fading: edge to edge, it has nowhere to grow from. It takes no taps as it goes.
class _Shown extends StatelessWidget {
  const _Shown({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: shown ? 1 : 0),
    duration: context.motion(Motion.light),
    builder: (context, value, child) => value == 0 && !shown
        ? const SizedBox.shrink()
        : IgnorePointer(
            ignoring: !shown,
            child: Opacity(opacity: value, child: child),
          ),
    child: child,
  );
}
