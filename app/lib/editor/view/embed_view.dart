import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../renderers/code_highlighter.dart';
import '../../services/short_key.dart';
import '../model/editor_link.dart';
import 'editor_styles.dart';
import 'embed_bodies.dart';
import 'embed_card.dart';
import 'link_host.dart';
import 'note_embed_card.dart';
import 'web_picture.dart';

/// The embeds an editor has loaded, so a block drawn again (the caret leaving it) shows them at
/// once instead of loading and growing. Kept while the editor lives: an embedded file changed
/// elsewhere shows its new content when the note is opened again.
class EmbedCache {
  final _done = <LinkTarget, EmbedContent>{};
  final _loading = <LinkTarget, Future<EmbedContent>>{};

  /// The long notes shown whole, not only their start.
  final whole = <LinkTarget>{};

  EmbedContent? peek(LinkTarget target) => _done[target];

  Future<EmbedContent> load(LinkTarget target, Future<EmbedContent> Function() fetch) =>
      _loading[target] ??= fetch().then((c) => _done[target] = c);
}

/// An embed away from the caret (internal EDITOR §6, internal PARITY M16): an image at its size (`|300`,
/// `|300x200`), a note or its section on a card that folds ([NoteEmbedCard]), a PDF or a canvas as a card that opens it (a
/// canvas with its board in it, [FileEmbedBodies]), a missing file dimmed. A tap shows the source
/// like any rendered block; the card's arrow opens the file.
class EmbedView extends StatefulWidget {
  const EmbedView({
    super.key,
    required this.target,
    required this.host,
    required this.cache,
    required this.highlighter,
    this.size,
  });

  final LinkTarget target;
  final LinkHost host;
  final EmbedCache cache;

  /// Highlights an embedded note's code.
  final CodeHighlighter highlighter;

  /// An image's size, the text after `|`.
  final String? size;

  @override
  State<EmbedView> createState() => _EmbedViewState();
}

class _EmbedViewState extends State<EmbedView> {
  EmbedContent? _content;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EmbedView old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) _load();
  }

  void _load() {
    final target = widget.target;
    _content = widget.cache.peek(target);
    if (_content != null) return;
    widget.cache.load(target, () => widget.host.embed(target)).then((c) {
      if (mounted && widget.target == target) setState(() => _content = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = EditorStyles.of(context);
    return switch (_content) {
      null => SizedBox(height: e.gap * 3),
      final ImageEmbed image => Padding(
        padding: EdgeInsets.symmetric(vertical: e.cardSpace),
        child: _image(image, e),
      ),
      final NoteEmbed note => NoteEmbedCard(
        note: note,
        part: switch (widget.target) {
          WikiLinkTarget(:final target) => target.heading?.replaceAll('#', ' › ') ?? target.blockId,
          _ => null,
        },
        choiceKey: shortKey(switch (widget.target) {
          WikiLinkTarget(:final target) => '${target.target}#${target.heading ?? target.blockId ?? ''}',
          final other => '$other',
        }),
        highlighter: widget.highlighter,
        whole: widget.cache.whole.contains(widget.target),
        onWhole: (whole) => setState(() {
          whole ? widget.cache.whole.add(widget.target) : widget.cache.whole.remove(widget.target);
        }),
        onOpen: () => widget.host.open(widget.target),
      ),
      final FileEmbed file => _card(
        e,
        _icon(file.kind),
        file.name,
        detail: _kind(file.kind),
        body: FileEmbedBodies.maybeOf(context)?.builder(file, embedBodyHeight(widget.size)),
      ),
      final MissingEmbed missing => _card(
        e,
        FLucideIcons.fileX,
        missing.name,
        detail: 'Not found',
        missing: true,
      ),
    };
  }

  Widget _image(ImageEmbed image, EditorStyles e) {
    final size = RegExp(r'^\s*(\d+)(?:x(\d+))?\s*$').firstMatch(widget.size ?? '');
    final width = size == null ? null : double.parse(size[1]!);
    final height = size?[2] == null ? null : double.parse(size![2]!);
    Widget broken(BuildContext _, Object _, StackTrace? _) =>
        _card(e, AppIcons.picture, image.name, detail: 'Can’t show this image', missing: true);
    final bytes = image.bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(e.radius),
      child: bytes != null
          ? Image(
              image: CappedImage.memory(bytes, width: pictureWidth(context, width)),
              width: width,
              height: height,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: broken,
            )
          : WebPicture(
              url: image.url!,
              onOpen: () => widget.host.open(widget.target),
              picture: (_) => Image(
                image: CappedImage(NetworkImage(image.url!)),
                width: width,
                height: height,
                fit: BoxFit.contain,
                errorBuilder: broken,
              ),
            ),
    );
  }

  /// A card the width of the line: an icon, the name, a detail, the arrow that opens it, and
  /// [body] under them.
  Widget _card(
    EditorStyles e,
    IconData icon,
    String title, {
    String? detail,
    Widget? body,
    bool missing = false,
  }) => EmbedCard(
    icon: icon,
    title: title,
    detail: detail,
    missing: missing,
    onOpen: missing ? null : () => widget.host.open(widget.target),
    body: body == null
        ? null
        : Padding(padding: EdgeInsets.fromLTRB(e.gap * 1.25, 0, e.gap * 1.25, e.gap), child: body),
  );

  static IconData _icon(FileEmbedKind kind) => switch (kind) {
    FileEmbedKind.pdf => AppIcons.pdf,
    FileEmbedKind.canvas => AppIcons.canvas,
    FileEmbedKind.audio => AppIcons.audio,
    FileEmbedKind.video => AppIcons.video,
    FileEmbedKind.other => AppIcons.file,
  };

  static String _kind(FileEmbedKind kind) => switch (kind) {
    FileEmbedKind.pdf => 'PDF',
    FileEmbedKind.canvas => 'Canvas',
    FileEmbedKind.audio => 'Audio',
    FileEmbedKind.video => 'Video',
    FileEmbedKind.other => 'File',
  };
}

/// How many pixels across a note's picture is decoded, shown [width] wide or as wide as it fits: a
/// photo whole takes some 48 MB. No less than the window has, or the picture is wide, so nothing of it is
/// lost; in steps, so a window made wider doesn't decode it again at each frame.
int pictureWidth(BuildContext context, double? width) {
  const step = 512;
  final window = MediaQuery.sizeOf(context).width;
  final shown = width == null || width > window ? window : width;
  // At least a pixel a point: a picture's own size is one, on any screen.
  final pixels = shown * math.max(1, MediaQuery.devicePixelRatioOf(context));
  return math.max(1, (pixels / step).ceil()) * step;
}
