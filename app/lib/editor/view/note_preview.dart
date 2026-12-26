import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart' show VaultItemKind, VaultPath;

import '../../design/design.dart';
import '../model/editor_link.dart';
import 'editor_styles.dart';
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
    this.laidWidth,
  });

  /// What [previewText] left of the note.
  final String text;

  /// Loads a picture ([LinkHost.embed] of the note's own links).
  final Future<EmbedContent> Function(LinkTarget target) embed;

  /// The body text's size, in points.
  final double textSize;

  /// The tallest it gets; null: as tall as it is given.
  final double? maxHeight;

  /// The width [textSize] and the lines' ends are for, whatever width it is given: it is then the
  /// same picture, only bigger or smaller (a card resized with its page: its lines hold still).
  /// Null: the lines end where it does.
  final double? laidWidth;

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
        child: switch (laidWidth) {
          final width? => _scaled(width / scale),
          null => LayoutBuilder(builder: (context, room) => _scaled(room.maxWidth / scale)),
        },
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
                final bytes? => Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  // A miniature's worth: a photo whole would take tens of megabytes.
                  cacheWidth: 360,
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
