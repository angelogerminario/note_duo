import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import 'app_icons.dart';
import 'folder_looks.dart';

/// Picks one of the vault's [folders] (its root among them) in a panel: a tree of rows, each
/// indented by its depth, the [current] one checked and off. The panel closes, then [onPick]
/// runs. Move To, and where new things go (Settings). Keys: `move-to` on the list,
/// `move-to-<path>` on each row.
void openFolderPicker(
  BuildContext context, {
  required String title,
  required List<VaultPath> folders,
  required Map<VaultPath, FolderLook> looks,
  required VaultPath? current,
  required ValueChanged<VaultPath> onPick,
}) => openPanel<void>(
  context,
  title: title,
  (panel) => _FolderList(
    folders: folders,
    looks: looks,
    current: current,
    onPick: (folder) {
      Navigator.of(panel).pop();
      onPick(folder);
    },
  ),
).ignore();

class _FolderList extends StatelessWidget {
  const _FolderList({
    required this.folders,
    required this.looks,
    required this.current,
    required this.onPick,
  });

  final List<VaultPath> folders;
  final Map<VaultPath, FolderLook> looks;
  final VaultPath? current;
  final ValueChanged<VaultPath> onPick;

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    final size = MediaQuery.sizeOf(context);
    final compact = Breakpoints.isCompact(size.width);
    final muted = context.theme.colors.mutedForeground;
    return SizedBox(
      key: const Key('move-to'),
      width: compact ? null : 360,
      height: compact ? size.height * 0.6 : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The panel's header says it.
          SizedBox(height: pad / 2),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad / 2, 0, pad / 2, pad),
              child: ItemGroup(
                children: [
                  for (final folder in folders)
                    FItem(
                      key: ValueKey('move-to-${folder.value}'),
                      enabled: folder != current,
                      prefix: Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: pad * (folder.components.length - 1).clamp(0, 8),
                        ),
                        child: folder.isRoot
                            ? Icon(AppIcons.vault, color: muted)
                            : Icon(
                                folderIcon(looks[folder]),
                                color: folderColor(looks[folder], context.tokens.named) ?? muted,
                              ),
                      ),
                      title: Text(
                        folder.isRoot ? 'Vault root' : folder.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      suffix: folder == current ? const Icon(FLucideIcons.check) : null,
                      onPress: () => onPick(folder),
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
