import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'trash.dart';

// Emptying the trash: the one place where files are deleted for good, always asked about.

/// Empty Trash for the Trash page's ⋯; nothing in a read-only vault or with nothing to delete.
List<FItemGroupMixin> emptyTrashItems(BuildContext context, WidgetRef ref) {
  final items = ref.read(trashedProvider).value ?? const [];
  if (items.isEmpty || !(ref.read(noteActionsProvider)?.canWrite ?? false)) return const [];
  return [
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('empty-trash'),
          icon: AppIcons.delete,
          title: 'Empty Trash…',
          destructive: true,
          onPress: () => unawaited(_empty(context, ref, items)),
        ),
      ],
    ),
  ];
}

/// Deletes [items] for good once said yes to: those listed when it was asked, not one that came
/// to the trash since.
Future<void> _empty(BuildContext context, WidgetRef ref, List<TrashedItem> items) async {
  final actions = ref.read(noteActionsProvider);
  if (actions == null) return;
  final notices = Notices.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final many = items.length != 1;
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AppDialog(
      key: const Key('empty-trash-dialog'),
      title: const Text('Empty the trash?'),
      body: Text(
        many
            ? 'This permanently deletes ${items.length} items. You can’t undo this.'
            : 'This permanently deletes “${itemTitle(items.single.from ?? items.single.path)}”. You '
                  'can’t undo this.',
      ),
      actions: [
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('empty-trash-confirm'),
          label: 'Empty Trash',
          destructive: true,
          onPress: () => Navigator.of(dialog).pop(true),
        ),
      ],
    ),
  );
  if (yes != true) return;
  try {
    await actions.emptyTrash([for (final item in items) item.path]);
  } on Object catch (e) {
    notices.say(describeFileError(e), icon: AppIcons.warning, key: const Key('trash-error'));
  } finally {
    // The vault doesn't report what happens in its trash.
    container.invalidate(trashedProvider);
  }
}

/// ⋯ in the Trash's page header, where there is room for one; off with nothing to empty.
class TrashMenuButton extends ConsumerWidget {
  const TrashMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final any = ref.watch(trashedProvider).value?.isNotEmpty ?? false;
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    return Builder(
      builder: (anchor) => ChromeButton(
        key: const Key('trash-more'),
        icon: AppIcons.more,
        semanticsLabel: 'More',
        onPress: any && canWrite
            ? () => showMenuOverlay(context: anchor, menu: emptyTrashItems(context, ref))
            : null,
      ),
    );
  }
}
