import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../editor/editor.dart';
import '../../ink/canvas_palette.dart';
import '../../services/services.dart';
import '../../surface/board_viewport.dart';
import '../recording/audio_card.dart';
import '../recording/canvas_recordings.dart';
import 'card_overflow.dart';
import 'card_strip.dart';
import 'card_text.dart';
import 'outline_pieces.dart';
import 'web_page.dart';

/// A card on the board at its canvas size (CANVAS.md §1–2): a text card's Markdown as the
/// editor draws it away from the caret, a note live from its open document, an image, a file,
/// or a web page live ([WebPage], keyed by [page] so it can move to the editing layer; without
/// a key, its address: a board in a note shows no pages). File and web cards have their title
/// strip ([CardStrip]) inside their top, following [viewport]'s zoom; [opens] and [onOpen] are
/// its ↗'s. A web card [browsing] (live, in the editing layer) has ← and ↻ there too.
class CanvasCard extends ConsumerWidget {
  const CanvasCard({
    super.key,
    required this.node,
    required this.palette,
    required this.viewport,
    this.page,
    this.opens = true,
    this.onOpen,
    this.browsing = false,
    this.recordings,
    this.overflow,
  });

  final CanvasNode node;
  final CanvasPalette palette;
  final BoardViewport viewport;

  /// The key of a web card's page ([WebPageKeys]).
  final WebPageKey? page;
  final bool opens;
  final VoidCallback? onOpen;
  final bool browsing;

  /// The canvas's recordings: an audio card plays in its player (null: in a note).
  final CanvasRecordings? recordings;

  /// Hears which text cards have more text than room (null: in a note).
  final CardOverflow? overflow;

  Color get _ground => switch (palette.color(node.color)) {
    final color? => palette.tint(color),
    null => palette.card,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = palette.color(node.color);
    Widget strip(Widget child, {List<StripButton> buttons = const []}) => CardStrip(
      node: node,
      viewport: viewport,
      palette: palette,
      color: color,
      opens: opens,
      onOpen: onOpen,
      buttons: buttons,
      child: child,
    );
    return switch (node.content) {
      TextContent(:final text) => CardSurface(
        palette: palette,
        color: color,
        child: CardText(text, color: _ground, id: node.id, overflow: overflow, room: node.frame.height),
      ),
      FileContent(:final path) when VaultPath(path).kind == VaultItemKind.audio => CardSurface(
        palette: palette,
        color: color,
        child: strip(AudioCardBody(id: node.id, path: VaultPath(path), recordings: recordings)),
      ),
      FileContent(:final path) => _FileCard(
        path: VaultPath(path),
        palette: palette,
        color: color,
        strip: strip,
      ),
      LinkContent(:final url) => CardSurface(
        palette: palette,
        color: color,
        page: browsing,
        child: () {
          final page = this.page;
          final loads = isWebAddress(url) && ref.watch(webLoadsProvider(url));
          final asks = isWebAddress(url) && ref.watch(WebContent.preference.provider) == WebContent.ask;
          final body = page != null && ref.watch(webViewsProvider) && loads
              ? WebPage(key: page, url: url, nav: page.nav)
              : _Link(
                  url,
                  onShow: loads || !asks ? null : () => ref.read(webShownProvider.notifier).show(url),
                );
          if (!browsing || page == null || !loads) return strip(body);
          final nav = page.nav;
          return ListenableBuilder(
            listenable: nav,
            child: body,
            builder: (_, body) => strip(
              body!,
              buttons: [
                (
                  key: ValueKey('strip-back-${node.id}'),
                  icon: FLucideIcons.arrowLeft,
                  label: 'Back',
                  onPress: nav.canGoBack ? nav.back : null,
                ),
                (
                  key: ValueKey('strip-reload-${node.id}'),
                  icon: FLucideIcons.rotateCw,
                  label: 'Reload',
                  onPress: nav.reload,
                ),
              ],
            ),
          );
        }(),
      ),
      UnknownContent(:final type) => CardSurface(
        palette: palette,
        color: color,
        child: _Label(icon: FLucideIcons.circleHelp, title: type, detail: 'Unsupported card'),
      ),
      GroupContent() || InkContent() => const SizedBox.shrink(),
    };
  }
}

/// The card look: the card surface, a 1.5-point outline (in the card's color, with a light
/// tint, when it has one) in front of what it holds (a title strip's fill doesn't cover it),
/// the theme's medium radius.
class CardSurface extends StatelessWidget {
  const CardSurface({
    super.key,
    required this.palette,
    required this.color,
    required this.child,
    this.page = false,
  });

  final CanvasPalette palette;
  final Color? color;
  final Widget child;

  /// A live web card's page: its outline in pieces, which leave the page its own pointer on
  /// macOS ([outlinePieces], internal 1159). Otherwise one shape, which there keeps a web
  /// card's page the board's: a click selects the card, a scroll pans the board.
  final bool page;

  @override
  Widget build(BuildContext context) {
    final radius = context.theme.style.borderRadius.md;
    final color = this.color;
    final outline = color ?? palette.cardBorder;
    final surface = Container(
      decoration: BoxDecoration(
        color: color == null ? palette.card : palette.tint(color),
        borderRadius: radius,
      ),
      foregroundDecoration: page
          ? null
          : BoxDecoration(
              border: Border.all(color: outline, width: CanvasPalette.cardBorderWidth),
              borderRadius: radius,
            ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
    if (!page) return surface;
    return CustomPaint(
      key: const ValueKey('card-outline-pieces'),
      foregroundPainter: OutlinePainter(color: outline, width: CanvasPalette.cardBorderWidth, radius: radius),
      child: surface,
    );
  }
}

class _FileCard extends ConsumerWidget {
  const _FileCard({required this.path, required this.palette, required this.color, required this.strip});

  final VaultPath path;
  final CanvasPalette palette;
  final Color? color;

  /// The card's title strip over its body.
  final Widget Function(Widget body) strip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget surface(Widget child) => CardSurface(palette: palette, color: color, child: strip(child));
    // The strip has the name: the body says where the file is and what it is.
    final notFound = _Label(icon: FLucideIcons.fileX, title: path.value, detail: 'Not found', dim: true);
    final missing = surface(notFound);
    switch (path.kind) {
      case VaultItemKind.note:
        final document = ref.watch(noteDocumentProvider(path));
        return switch (document) {
          AsyncData(value: final d?) => surface(
            ListenableBuilder(
              listenable: d,
              builder: (_, _) =>
                  CardText(d.doc.text, color: color == null ? palette.card : palette.tint(color!)),
            ),
          ),
          AsyncData() || AsyncError() => missing,
          _ => surface(const SizedBox.shrink()),
        };
      case VaultItemKind.image:
        return switch (ref.watch(canvasFileBytesProvider(path))) {
          AsyncData(value: final bytes?) => ClipRRect(
            borderRadius: context.theme.style.borderRadius.md,
            child: strip(
              Image(
                image: CappedImage.memory(bytes),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => notFound,
              ),
            ),
          ),
          AsyncData() || AsyncError() => missing,
          _ => const SizedBox.shrink(),
        };
      case final kind:
        return surface(_Label(icon: pathIcon(context, path), title: path.value, detail: _kindName(kind)));
    }
  }

  static String _kindName(VaultItemKind kind) => switch (kind) {
    VaultItemKind.canvas => 'Canvas',
    VaultItemKind.pdf => 'PDF',
    VaultItemKind.audio => 'Audio',
    VaultItemKind.video => 'Video',
    VaultItemKind.drawing => 'Drawing',
    _ => 'File',
  };
}

/// A file's bytes for an image card; null when it isn't in the vault.
final canvasFileBytesProvider = FutureProvider.autoDispose.family<Uint8List?, VaultPath>((ref, path) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return null;
  try {
    return await session.vault.readBytes(path);
  } on VaultException {
    return null;
  }
}, retry: (_, _) => null);

class _Link extends StatelessWidget {
  const _Link(this.url, {this.onShow});

  final String url;

  /// Loads the page here; null when it loads by itself, or never.
  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final label = _Label(icon: FLucideIcons.globe, title: url, detail: 'Web page');
    if (onShow == null) return label;
    return Stack(
      fit: StackFit.expand,
      children: [
        label,
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: FButton(
              key: const Key('show-web-page'),
              variant: FButtonVariant.outline,
              mainAxisSize: MainAxisSize.min,
              onPress: onShow,
              child: const Text('Show Page'),
            ),
          ),
        ),
      ],
    );
  }
}

/// An icon, a title and a detail line, top left; cut at the card's edge when the card is too
/// short for them.
class _Label extends StatelessWidget {
  const _Label({required this.icon, required this.title, required this.detail, this.dim = false});

  final IconData icon;
  final String title, detail;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final muted = context.theme.colors.mutedForeground;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: UnconstrainedBox(
              constrainedAxis: Axis.horizontal,
              alignment: AlignmentDirectional.topStart,
              clipBehavior: Clip.hardEdge,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: dim ? TextStyle(color: muted) : const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.sm.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
