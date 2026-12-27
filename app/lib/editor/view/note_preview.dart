import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart' show VaultItemKind, VaultPath;

import '../../design/design.dart';
import '../../renderers/code_highlighter.dart';
import '../model/editor_link.dart';
import 'editor_styles.dart';
import 'embed_bodies.dart';
import 'embed_card.dart';
import 'embed_view.dart';
import 'link_host.dart';
import 'preview_lines.dart';

/// The top of a note in miniature, as wide as it is given and as tall ([maxHeight]: as tall as the
/// note, up to that): its blocks as the editor draws them ([PreviewLines]: tables, code, callouts,
/// checkboxes…), its vault's pictures too, scaled down so its text is [textSize] whatever the note's size in Appearance or the device's. A picture of the note, not text to
/// read or tap. A picture from the web stays a link: a page that lists notes must not call the
/// servers they mention.
class NotePreview extends StatelessWidget {
  const NotePreview({
    super.key,
    required this.text,
    required this.embed,
    this.textSize = phoneText,
    this.maxHeight,
  });

  /// What [previewText] left of the note.
  final String text;

  /// Loads a picture ([LinkHost.embed] of the note's own links).
  final Future<EmbedContent> Function(LinkTarget target) embed;

  /// The body text's size, in points.
  final double textSize;

  /// The tallest it gets; null: as tall as it is given.
  final double? maxHeight;

  /// [textSize] in a phone's small card.
  static const phoneText = 6.0;

  @override
  Widget build(BuildContext context) {
    final scale = textSize / (EditorStyles.of(context).body.fontSize ?? 16);
    return _OnlyLook(
      child: ConstrainedBox(
        constraints: switch (maxHeight) {
          final max? => BoxConstraints(minWidth: double.infinity, maxHeight: max),
          null => const BoxConstraints.expand(),
        },
        child: LayoutBuilder(builder: (context, room) => _scaled(room.maxWidth / scale)),
      ),
    );
  }

  Widget _scaled(double width) => FittedBox(
    fit: BoxFit.fitWidth,
    alignment: AlignmentDirectional.topStart,
    clipBehavior: Clip.hardEdge,
    child: SizedBox(
      width: width,
      child: MediaQuery.withNoTextScaling(
        child: PreviewLines(text: text, embed: _picture),
      ),
    ),
  );

  Widget? _picture(InlineNode node) {
    final target = linkTargetOf(node);
    final file = switch (target) {
      WikiLinkTarget(:final target) => target.target,
      UrlLinkTarget(:final url) when !url.contains('://') => url,
      _ => null,
    };
    if (target == null || file == null || VaultPath(file).kind != VaultItemKind.image) return null;
    return _Picture(key: ValueKey(target), target: target, embed: embed);
  }
}

/// The top of a note's page scaled down (internal 1955): laid out as on a phone, [pageWidth] wide with
/// the text at its size in Appearance, its pictures and embedded notes too, then as wide as it is given
/// and as tall ([maxHeight]: as tall as the note, up to that). Only to look at. A picture from the web is
/// the card a note shows for one it may not load, and a canvas is its name.
class NotePage extends ConsumerWidget {
  const NotePage({super.key, required this.text, required this.links, required this.embeds, this.maxHeight});

  /// What [previewText] left of the note.
  final String text;

  /// The note's own links.
  final LinkHost links;
  final EmbedCache embeds;

  /// The tallest it gets; null: as tall as it is given.
  final double? maxHeight;

  /// A phone's page.
  static const pageWidth = 390.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final highlighter = ref.watch(codeHighlighterProvider);
    final column = pageWidth - EditorStyles.of(context).sidePadding * 2;
    final media = MediaQuery.of(context);
    return _OnlyLook(
      child: ConstrainedBox(
        constraints: switch (maxHeight) {
          final max? => BoxConstraints(minWidth: double.infinity, maxHeight: max),
          null => const BoxConstraints.expand(),
        },
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: AlignmentDirectional.topStart,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: column,
            child: MediaQuery(
              // Pictures are decoded for a card, not for the window.
              data: media.copyWith(
                size: Size(pageWidth, media.size.height),
                devicePixelRatio: media.devicePixelRatio * 0.4,
              ),
              child: FileEmbedBodies(
                builder: noFileEmbedBody,
                child: PreviewLines(text: text, embed: (node) => _embed(node, highlighter)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _embed(InlineNode node, CodeHighlighter highlighter) {
    final target = linkTargetOf(node);
    if (target == null) return null;
    if (target case UrlLinkTarget(:final url) when url.contains('://')) {
      final host = Uri.tryParse(url)?.host ?? '';
      return EmbedCard(icon: AppIcons.picture, title: host.isEmpty ? url : host, detail: 'Web picture');
    }
    return EmbedView(
      target: target,
      host: links,
      cache: embeds,
      highlighter: highlighter,
      size: node.target?.alias,
    );
  }
}

/// No taps, no focus, nothing read out: the card around it says what it is.
class _OnlyLook extends StatelessWidget {
  const _OnlyLook({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeFocus(child: ExcludeSemantics(child: child)),
  );
}

/// The note's text a [NotePreview] needs: its first [length] characters (whole lines) from after
/// its frontmatter and, when its first heading is its [title] (shown over the preview), from
/// after that.
String previewText(String text, {String? title, int length = 3000}) {
  // The cut is made where a line ends: half a `![[picture]]` would show as text.
  final cut = text.length <= length ? text.length : text.lastIndexOf('\n', length) + 1;
  final top = text.substring(0, cut == 0 ? math.min(length, text.length) : cut);
  var start = 0;
  for (final block in splitBlocks(top)) {
    final heading = block.kind == BlockKind.heading;
    if (heading && block.source.substring(block.prefixLength).trim() == title) {
      return top.substring(start + block.source.length);
    }
    if (block.kind != BlockKind.frontmatter && block.kind != BlockKind.blank) break;
    start += block.source.length;
  }
  return top.substring(start);
}

/// A vault's picture across the preview, cropped to one shape so nothing moves as it loads.
class _Picture extends StatefulWidget {
  const _Picture({super.key, required this.target, required this.embed});

  final LinkTarget target;
  final Future<EmbedContent> Function(LinkTarget target) embed;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  late final Future<Uint8List?> _bytes = widget
      .embed(widget.target)
      .then((content) => content is ImageEmbed ? content.bytes : null);

  @override
  Widget build(BuildContext context) {
    final e = EditorStyles.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: e.gap / 2),
      child: AspectRatio(
        aspectRatio: 3 / 2,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(e.radius),
          child: ColoredBox(
            color: context.theme.colors.muted,
            child: FutureBuilder(
              future: _bytes,
              builder: (context, loaded) => switch (loaded.data) {
                final bytes? => Image(
                  // A miniature's worth: a photo whole would take tens of megabytes.
                  image: CappedImage.memory(bytes, width: 360),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                null => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
