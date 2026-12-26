import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'add_files.dart';
import 'library_state.dart';
import 'move_drop_target.dart';
import 'new_items.dart';

/// The Files section's header: a drop here moves into the vault's root; its "+" (a writable vault)
/// opens a menu that makes a new note, canvas, paper, deck, board or folder at the root, or brings
/// files, photos or a scan into it (the sidebar's "new" rows gone, internal 1015), unless [makes]
/// is false. Its title folds the tree or unfolds it ([open], [onToggle]).
class FilesHeader extends ConsumerStatefulWidget {
  const FilesHeader({super.key, this.open = true, this.onToggle, this.makes = true});

  final bool open;
  final VoidCallback? onToggle;

  /// Whether it has the + (a phone's Home has its own, beside the bar of screens).
  final bool makes;

  @override
  ConsumerState<FilesHeader> createState() => _FilesHeaderState();
}

class _FilesHeaderState extends ConsumerState<FilesHeader> {
  /// The "+", where its menu opens (forui's header action doesn't hand out its context).
  final _action = GlobalKey();

  void _menu() {
    final anchor = _action.currentContext;
    if (anchor == null) return;
    showMenuOverlay(
      context: anchor,
      menu: [
        FItemGroup(children: newItems(context, ref, VaultPath.root)),
        addFilesGroup(context, ref, VaultPath.root),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final makes = widget.makes && ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    final dropHere = ref.watch(libraryDropTargetProvider.select((t) => t?.isRoot ?? false));
    return MoveDropTarget(
      key: const Key('files-header'),
      folder: VaultPath.root,
      child: MoveDropTarget.highlight(
        context,
        dropHere: dropHere,
        child: SidebarHeader(
          label: 'Files',
          open: widget.open,
          onToggle: widget.onToggle,
          action: makes
              ? KeyedSubtree(
                  key: _action,
                  child: const Icon(AppIcons.add, key: Key('files-menu')),
                )
              : null,
          onAction: makes ? _menu : null,
        ),
      ),
    );
  }
}
