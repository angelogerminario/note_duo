import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show Footnote;

import '../../design/design.dart';
import '../model/editor_link.dart';
import 'editor_styles.dart';
import 'link_host.dart';
import 'note_blocks_view.dart';
import 'note_preview.dart';

/// A long press on a link (internal PARITY M36): where it goes, above Open, Open in New Tab, Open Beside
/// ([onBeside]; null without room for two sides), Edit Link and Copy Link. [onEdit] puts the caret in the link's text (its source shows); null in a read-only
/// note.
List<FItemGroupMixin> linkMenu({
  required EditorLink link,
  required LinkHost host,
  VoidCallback? onEdit,
  VoidCallback? onBeside,
  bool tabs = true,
}) {
  final target = link.target;
  return [
    _CardGroup(
      key: const Key('link-preview'),
      child: FutureBuilder(
        future: host.preview(target),
        builder: (context, snapshot) => switch (snapshot.data) {
          final p? => LinkPreviewView(preview: p),
          null => SizedBox(height: EditorStyles.of(context).gap * 4),
        },
      ),
    ),
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('link-open'),
          icon: AppIcons.open,
          title: 'Open',
          onPress: () => host.open(target),
        ),
        if (target is WikiLinkTarget && tabs) openInNewTabItem(() => host.open(target, place: LinkPlace.newTab)),
        if (target is WikiLinkTarget && onBeside != null)
          MenuAction(
            key: const Key('link-beside'),
            icon: FLucideIcons.columns2,
            title: 'Open Beside',
            onPress: onBeside,
          ),
        if (onEdit != null) MenuAction(icon: AppIcons.edit, title: 'Edit Link', onPress: onEdit),
        if (target case UrlLinkTarget(:final url))
          MenuAction(
            icon: AppIcons.copy,
            title: 'Copy Link',
            onPress: () => Clipboard.setData(ClipboardData(text: url)),
          ),
      ],
    ),
  ];
}

/// A tap on a footnote's mark: its text, above Edit Footnote ([onEdit]: the caret in it; null in a
/// read-only note, or for a footnote without a text).
List<FItemGroupMixin> footnoteMenu(Footnote footnote, {VoidCallback? onEdit}) => [
  _CardGroup(
    key: const Key('footnote'),
    child: switch (footnote.text?.trim()) {
      final text? when text.isNotEmpty => SingleChildScrollView(child: NoteBlocksView(text: text)),
      _ => Builder(
        builder: (context) =>
            Text('Footnote ${footnote.number} has no text yet.', style: context.text.mutedXs),
      ),
    },
  ),
  if (onEdit != null)
    FItemGroup(
      children: [MenuAction(icon: AppIcons.edit, title: 'Edit Footnote', onPress: onEdit)],
    ),
];

/// A card as a menu's first group: a link's preview, a footnote's text, as tall as it needs up to
/// a limit. A sliver where forui lays the menu's groups out as slivers (a sheet).
class _CardGroup extends StatelessWidget with FItemGroupMixin {
  const _CardGroup({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final e = EditorStyles.of(context);
    final data = FInheritedItemData.maybeOf(context);
    final card = Padding(
      padding: EdgeInsets.all(e.gap / 2),
      child: FCard(
        child: Padding(
          padding: EdgeInsets.all(e.gap * 1.5),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: e.gap * 45, maxHeight: e.gap * 30),
            child: child,
          ),
        ),
      ),
    );
    return data != null && !data.intrinsicWidth ? SliverToBoxAdapter(child: card) : card;
  }
}

/// A link's preview: a note's first blocks drawn as the editor draws them away from the caret,
/// or the URL or tag.
class LinkPreviewView extends StatelessWidget {
  const LinkPreviewView({super.key, required this.preview, this.peek});

  final LinkPreview preview;

  /// In the card by a link under the mouse: the note's name over its first lines, small; how its
  /// pictures load ([LinkHost.embed]).
  final Future<EmbedContent> Function(LinkTarget target)? peek;

  @override
  Widget build(BuildContext context) {
    final text = preview.text;
    final title = Text(preview.title, style: context.text.sm.semiBold);
    if (text == null) {
      return preview.missing
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                Text('Not created yet. Open it to create the note.', style: context.text.mutedXs),
              ],
            )
          : title;
    }
    final embed = peek;
    if (embed == null) return SingleChildScrollView(child: NoteBlocksView(text: text));
    final e = EditorStyles.of(context);
    final start = previewText(text, title: preview.title);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: e.gap * 0.75,
      children: [
        Text(preview.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.lg.semiBold),
        if (start.trim().isEmpty)
          Text('Empty note', style: context.text.mutedSm)
        else
          NotePreview(
            text: start,
            embed: embed,
            textSize: context.text.sm.fontSize ?? 13,
            maxHeight: e.gap * 26,
          ),
      ],
    );
  }
}
