import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../editor/editor.dart';
import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../../surface/board_wheel.dart';
import '../board/board_world.dart';
import '../board/dot_grid.dart';
import '../board/paper_pages.dart';
import '../document/canvas_document.dart';
import '../document/canvas_document_provider.dart';
import 'two_fingers.dart';

/// The body of a file embed's card in a note ([FileEmbedBodies]): a canvas's board, else none.
Widget? canvasEmbedBody(FileEmbed file, double height) => switch (file) {
  FileEmbed(kind: FileEmbedKind.canvas, :final path?) => CanvasEmbed(path: path, height: height),
  _ => null,
};

/// A canvas embedded in a note (`![[Board.canvas]]`, CANVAS.md §3): its board, read-only and
/// live on the canvas's open document (a change in its tab shows at once). Two fingers pan and
/// pinch (one finger scrolls the note), a mouse drag pans, a pinch or ⌘-scroll zooms, a double
/// tap fits. Editing happens in the canvas: the card's arrow opens it.
class CanvasEmbed extends ConsumerWidget {
  const CanvasEmbed({super.key, required this.path, required this.height});

  final VaultPath path;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    key: ValueKey('canvas-embed-${path.value}'),
    height: height,
    child: ClipRRect(
      borderRadius: context.theme.style.borderRadius.md,
      child: switch (ref.watch(canvasDocumentProvider(path))) {
        AsyncData(value: final document?) => _MiniBoard(document),
        AsyncData() => const _Message('This canvas isn’t in the vault.'),
        AsyncError() => const _Message('This canvas can’t be opened.'),
        _ => const SizedBox.shrink(),
      },
    ),
  );
}

class _MiniBoard extends StatefulWidget {
  const _MiniBoard(this.document);

  final CanvasDocument document;

  @override
  State<_MiniBoard> createState() => _MiniBoardState();
}

class _MiniBoardState extends State<_MiniBoard> {
  final _viewport = BoardViewport();
  Size _size = Size.zero;
  bool _placed = false;

  @override
  void dispose() {
    _viewport.dispose();
    super.dispose();
  }

  /// Everything in view, at most at 100 %; a paper canvas's first page.
  void _fit({bool notify = true}) {
    final doc = widget.document.doc;
    final bounds = doc?.paper?.page(0) ?? doc?.contentBounds;
    if (_size.isEmpty) return;
    if (bounds == null) return _viewport.set(1, _size.center(Offset.zero), notify: notify);
    _viewport.fit(bounds, _size, padding: 24, notify: notify);
  }

  Map<Type, GestureRecognizerFactory> get _gestures => {
    TwoFingerRecognizer: GestureRecognizerFactoryWithHandlers<TwoFingerRecognizer>(
      () => TwoFingerRecognizer(debugOwner: this),
      (r) => r.onUpdate = _viewport.gesture,
    ),
    PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
      () => PanGestureRecognizer(debugOwner: this, supportedDevices: {PointerDeviceKind.mouse}),
      (r) => r.onUpdate = (d) => _viewport.panBy(d.delta),
    ),
    DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
      () => DoubleTapGestureRecognizer(debugOwner: this),
      (r) => r.onDoubleTap = _fit,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    // A paper canvas's desk and pages, in their tone's theme (CANVAS.md §4 "Paper").
    return PaperScope(changes: document, doc: () => document.doc, builder: _board);
  }

  Widget _board(BuildContext context, BoardLook look) {
    final palette = CanvasPalette.of(context, board: look.paper?.page);
    final document = widget.document;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _size = constraints.biggest;
        if (!_placed && !size.isEmpty) {
          _placed = true;
          _fit(notify: false);
        }
        return RawGestureDetector(
          gestures: _gestures,
          child: BoardWheel(
            viewport: _viewport,
            embedded: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (look.paper == null && look.grid != BoardGrid.none)
                  CustomPaint(
                    painter: DotGrid(_viewport, palette.gridDot, lines: look.grid == BoardGrid.lines),
                  ),
                AnimatedBuilder(
                  animation: _viewport,
                  builder: (_, child) => Transform(transform: _viewport.transform, child: child),
                  child: IgnorePointer(
                    // No board within a board: a note card's embeds here show as cards.
                    child: FileEmbedBodies(
                      builder: noFileEmbedBody,
                      child: ListenableBuilder(
                        listenable: document,
                        builder: (_, _) => Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.none,
                          children: [
                            if ((look.paper, document.doc?.paper) case (final l?, final p?))
                              PaperPages(paper: p, look: l, viewport: _viewport, size: size),
                            BoardWorld(
                              doc: document.doc ?? CanvasDoc(),
                              viewport: _viewport,
                              size: size,
                              palette: palette,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: document,
                  builder: (_, _) => (document.doc?.nodes.isEmpty ?? true)
                      ? const _Message('Empty canvas')
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text, textAlign: TextAlign.center, style: context.text.mutedSm),
    ),
  );
}
