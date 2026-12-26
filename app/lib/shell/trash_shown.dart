import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../features/library/library.dart' show moveToTrash;
import '../workspace/workspace.dart';

/// Trashes the file a page shows; Undo opens it again. Whether it went.
Future<bool> trashShown(BuildContext context, WidgetRef ref, VaultPath path) {
  final workspace = ref.read(workspaceProvider.notifier);
  return moveToTrash(
    context,
    ref,
    path,
    onRestored: (back) => workspace.open(Destination.open(back, back.kind)),
  );
}
