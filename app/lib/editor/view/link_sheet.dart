import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../model/editor_link.dart';
import 'link_host.dart';
import 'note_preview.dart';

/// A phone's held link to a note: the note comes up as a sheet, its name over its first lines;
/// pulled up (or Open) it opens. Edit Link ([onEdit]) puts the caret in the link's text; null in a
/// read-only note.
Future<void> showLinkSheet({
  required BuildContext context,
  required LinkTarget target,
  required LinkPreview preview,
  required LinkHost host,
  VoidCallback? onEdit,
}) => showPullSheet(
  context: context,
  onOpen: () => unawaited(host.open(target)),
  builder: (context, open) => LinkSheet(
    preview: preview,
    host: host,
    onOpen: open,
    onEdit: onEdit == null
        ? null
        : () {
            Navigator.of(context).pop();
            onEdit();
          },
  ),
);

class LinkSheet extends StatelessWidget {
  const LinkSheet({super.key, required this.preview, required this.host, required this.onOpen, this.onEdit});

  final LinkPreview preview;
  final LinkHost host;
  final VoidCallback onOpen;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = previewText(preview.text ?? '', title: preview.title);
    return Padding(
      key: const Key('link-sheet'),
      padding: EdgeInsets.fromLTRB(tokens.gap * 2.5, tokens.gap, tokens.gap * 2.5, tokens.padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.gap,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  preview.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pageNameStyle(context),
                ),
              ),
              if (onEdit != null)
                ChromeButton(
                  key: const Key('link-sheet-edit'),
                  icon: AppIcons.edit,
                  semanticsLabel: 'Edit Link',
                  onPress: onEdit,
                ),
              ChromeButton(
                key: const Key('link-sheet-open'),
                icon: AppIcons.open,
                semanticsLabel: 'Open',
                onPress: onOpen,
              ),
            ],
          ),
          if (text.trim().isEmpty)
            Text('Empty note', style: context.text.mutedSm)
          else
            NotePreview(
              text: text,
              embed: host.embed,
              textSize: context.text.md.fontSize ?? 16,
              maxHeight: double.maxFinite,
            ),
        ],
      ),
    );
  }
}
