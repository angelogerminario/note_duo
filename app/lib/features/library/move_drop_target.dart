import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/external_drop.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'library_operations.dart';
import 'library_state.dart';

/// A drop onto [folder] moves the dragged row into it, and files dropped from another app are
/// copied into it (internal 48), in a vault that can be written (a folder's tree row, and the
/// Files header for the vault's root). While a drag it can take is over it,
/// [libraryDropTargetProvider] names [folder] and [highlight] draws the drop color.
class MoveDropTarget extends ConsumerWidget {
  const MoveDropTarget({super.key, required this.folder, required this.child});

  final VaultPath folder;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    final drop = ref.read(libraryDropTargetProvider.notifier);
    return _FileDrops(
      folder: folder,
      child: DragTarget<LibraryDrag>(
        onWillAcceptWithDetails: (d) {
          final ok = canWrite && NoteActions.canMoveInto(d.data.path, folder);
          if (ok) drop.enter(folder);
          return ok;
        },
        onLeave: (_) => drop.leave(folder),
        onAcceptWithDetails: (d) {
          drop.leave(folder);
          runFileAction(context, ref, (a) => a.moveInto(d.data.path, folder));
        },
        builder: (context, _, _) => child,
      ),
    );
  }

  /// [child] on the drop color when [dropHere], in a sidebar row's rounded shape.
  static Widget highlight(BuildContext context, {required bool dropHere, required Widget child}) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: dropHere ? context.tokens.dropHighlight : null,
          borderRadius: context.theme.sidebarStyle.groupStyle.itemStyle.borderRadius,
        ),
        child: child,
      );
}

/// The whole library list: files from another app dropped beside its rows go to the vault's root, the
/// list framed meanwhile (internal 1981).
class LibraryDropArea extends ConsumerWidget {
  const LibraryDropArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dropHere = ref.watch(libraryDropTargetProvider.select((t) => t?.isRoot ?? false));
    return _FileDrops(
      folder: VaultPath.root,
      child: DecoratedBox(
        key: const Key('library-drop-area'),
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: dropHere ? Border.all(color: context.theme.colors.primary, width: 2) : null,
          borderRadius: BorderRadius.all(context.tokens.corner(8)),
        ),
        child: child,
      ),
    );
  }
}

/// Takes files and folders of other apps into [folder].
class _FileDrops extends ConsumerWidget {
  const _FileDrops({required this.folder, required this.child});

  final VaultPath folder;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(noteActionsProvider);
    final target = ref.read(libraryDropTargetProvider.notifier);
    return ExternalDropRegion(
      enabled: actions != null,
      hint: (drag) => actions!.canWrite
          ? addHint(drag, placeName(folder), folders: true)
          : const DropHint.refused('This vault is read-only'),
      onOver: (_, _) => target.enter(folder),
      onLeave: () => target.leave(folder),
      onDrop: (drop, _) async {
        target.leave(folder);
        final expanded = ref.read(expandedFoldersProvider.notifier);
        final result = await takeDrop(
          Notices.of(context),
          drop,
          place: placeName(folder),
          folders: true,
          save: (files) => actions!.bringIn(files, folder),
        );
        if (result.added.firstOrNull case final first?) expanded.reveal(first);
      },
      child: child,
    );
  }
}
