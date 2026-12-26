import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/document_scanner.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/files_picker.dart';
import '../../platform/pasteboard.dart';
import '../../platform/photo_picker.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'library_operations.dart';
import 'library_state.dart';

/// The rows that bring files from outside into [folder]: Add Files…, Add Photos… and, where the
/// device can scan, Scan a Document….
FItemGroup addFilesGroup(BuildContext context, WidgetRef ref, VaultPath folder) => FItemGroup(
  children: [
    MenuAction(
      key: const Key('menu-add-files'),
      icon: FLucideIcons.fileDown,
      title: 'Add Files…',
      onPress: () => _add(context, ref, folder, ref.read(filesPickerProvider).pick),
    ),
    MenuAction(
      key: const Key('menu-add-photos'),
      icon: AppIcons.picture,
      title: 'Add Photos…',
      onPress: () => _add(context, ref, folder, ref.read(photoPickerProvider).pick),
    ),
    if (ref.read(documentScannerProvider).available)
      MenuAction(
        key: const Key('menu-scan'),
        icon: FLucideIcons.scanLine,
        title: 'Scan a Document…',
        onPress: () => _add(context, ref, folder, () async {
          final pdf = await ref.read(documentScannerProvider).scan();
          return [
            if (pdf != null)
              PastedFile(bytes: pdf, name: 'Scan ${PastedFile.stamp(DateTime.now())}.pdf', extension: 'pdf'),
          ];
        }),
      ),
  ],
);

/// Copies what [pick] gives into [folder] and shows it in the tree; one file alone opens.
Future<void> _add(
  BuildContext context,
  WidgetRef ref,
  VaultPath folder,
  Future<List<PastedFile>> Function() pick,
) async {
  // Read before the dialog: a row's menu may be gone when it closes (another page, a fold).
  final expanded = ref.read(expandedFoldersProvider.notifier);
  final workspace = ref.read(workspaceProvider.notifier);
  final actions = ref.read(noteActionsProvider);
  if (actions == null) return;
  final List<VaultPath> added;
  try {
    final picked = await pick();
    if (picked.isEmpty) return;
    final now = DateTime.now();
    added = await actions.importFiles([
      for (final f in picked) (relativePath: f.fileName(now), bytes: f.bytes),
    ], folder);
  } on Object catch (error) {
    if (!context.mounted) return;
    return showFileError(context, switch (error) {
      ScanFailed(:final message) => message,
      FileDialogUnavailable(:final message) => message,
      _ => describeFileError(error),
    });
  }
  if (added.isEmpty) return;
  added.forEach(expanded.reveal);
  if (added.length == 1) workspace.open(Destination.open(added.single, added.single.kind));
}
