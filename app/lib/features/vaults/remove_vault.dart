import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// How a vault leaves the list: its files stay where they are, or are deleted too.
enum VaultLeave { keepFiles, deleteFiles }

/// Asks how [record] leaves the list, and once more before its files are deleted. Null: it stays. A
/// folder that can't be written only leaves the list.
Future<VaultLeave?> askRemoveVault(BuildContext context, VaultRecord record) async {
  final place = vaultPlace(record), name = record.name;
  final leave = await showAppDialog<VaultLeave>(
    context: context,
    builder: (dialog) {
      void pick(VaultLeave leave) => Navigator.of(dialog).pop(leave);
      return AppDialog(
        title: Text('Remove “$name”?'),
        body: Text(
          record.isReadOnly
              ? 'Its files stay in $place.'
              : 'Its files are in $place. Keep them there, or delete them too?',
        ),
        actions: [
          const DialogButton.cancel(key: Key('vault-remove-cancel')),
          DialogButton(
            key: const Key('vault-remove-confirm'),
            label: record.isReadOnly ? 'Remove' : 'Keep Files',
            onPress: () => pick(VaultLeave.keepFiles),
          ),
          if (!record.isReadOnly)
            DialogButton(
              key: const Key('vault-remove-files'),
              label: 'Delete Files…',
              destructive: true,
              onPress: () => pick(VaultLeave.deleteFiles),
            ),
        ],
      );
    },
  );
  if (leave != VaultLeave.deleteFiles || !context.mounted) {
    return leave == VaultLeave.deleteFiles ? null : leave;
  }
  final sure = await askConfirm(
    context,
    id: 'vault-delete',
    title: 'Delete the files of “$name”?',
    message: [
      'This deletes the folder $place and everything in it. You can’t undo this.',
      if (record.kind == VaultKind.git) 'Changes that aren’t uploaded yet are lost.',
    ].join(' '),
    action: 'Delete Files',
    destructive: true,
  );
  return sure ? leave : null;
}
