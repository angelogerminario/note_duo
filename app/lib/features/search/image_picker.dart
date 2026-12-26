import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// An image of the vault picked by name (a paper canvas's Image… paper, CANVAS.md §4
/// "Paper"); null when closed.
Future<VaultPath?> pickVaultImage(BuildContext context, WidgetRef ref) async {
  final session = ref.read(openVaultProvider).value;
  if (session == null) return null;
  final images = [
    for (final item in await session.vault.allItems())
      if (item.path.kind == VaultItemKind.image) item.path,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  VaultPath? picked;
  if (!context.mounted) return null;
  await showCommandDialog(
    context: context,
    title: 'Pick a Picture',
    hint: 'Find a picture',
    empty: 'No pictures',
    results: (query) async* {
      final q = query.trim().toLowerCase();
      yield [
        (
          label: 'Pictures',
          entries: [
            for (final path in images.where((p) => p.value.toLowerCase().contains(q)).take(60))
              CommandEntry(
                key: ValueKey('image-picker:${path.value}'),
                icon: AppIcons.picture,
                title: Text(path.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                details: switch (path.parent) {
                  final folder? when !folder.isRoot => Text(
                    folder.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  _ => null,
                },
                onPress: () => picked = path,
              ),
          ],
        ),
      ];
    },
  );
  return picked;
}
