import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'edited_text.dart';
import 'name_field.dart';
import 'phone_menus.dart';

/// The top of a note's page: its name large, always, as Obsidian's inline title, at 32 points times
/// the Size option ([EditorTextStyles.titleSize]: larger than any heading; internal 1061, 1072). On
/// a phone one plain line under it, "Projects · Edited 8 minutes ago": a tap shows the note in the
/// sidebar. With room both are in the page's bar (`PageHeader`).
class NoteHeading extends ConsumerWidget {
  const NoteHeading({super.key, required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    // Renamed in place; a new note's selected at once (internal 1167).
    final name = NameField(key: const Key('note-heading-title'), path: path, style: pageNameStyle(context));
    if (!ShellMetrics.isCompact(MediaQuery.sizeOf(context).width)) {
      return Padding(
        padding: EdgeInsets.only(top: gap, bottom: gap * 2),
        child: name,
      );
    }
    final vault = ref.watch(openVaultProvider.select((s) => s.value?.record.name)) ?? '';
    final folder = path.parent;
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          name,
          FTappable(
            key: const Key('note-folder'),
            semanticsLabel: 'Show in the files',
            onPress: () => showInSidebar(ref, path),
            // The line is thin; what takes the tap is big enough to hit (44 × 44).
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                alignment: AlignmentDirectional.centerStart,
                child: EditedText(
                  key: const Key('note-edited'),
                  path: path,
                  before: folder == null || folder.isRoot ? vault : folder.name,
                  style: context.text.mutedSm,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
