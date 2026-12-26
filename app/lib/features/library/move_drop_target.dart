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
    return ExternalDropRegion(
      enabled: canWrite,
      onOver: (_) => drop.enter(folder),
      onLeave: () => drop.leave(folder),
      onDrop: (d, _) async {
        drop.leave(folder);
        if (!d.hasFiles) return;
        final read = await d.readFiles();
        if (read.isEmpty || !context.mounted) return;
        final now = DateTime.now();
        final files = [for (final f in read) (relativePath: f.fileName(now), bytes: f.bytes)];
        await runFileAction(context, ref, (a) => a.importFiles(files, folder));
      },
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
