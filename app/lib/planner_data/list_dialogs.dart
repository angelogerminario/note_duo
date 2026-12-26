import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// Asks before list [name] goes with its [count] to-dos; true to delete.
Future<bool> confirmDeleteList(BuildContext context, String name, int count) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: Text('Delete “$name”?'),
        body: Text(
          count == 0
              ? 'Deletes the list from To-do.md.'
              : 'Deletes the list and its ${count == 1 ? 'to-do' : '$count to-dos'} from To-do.md.',
        ),
        actions: [
          const DialogButton.cancel(),
          DialogButton(
            key: const Key('delete-list-confirm'),
            label: 'Delete',
            destructive: true,
            onPress: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;
