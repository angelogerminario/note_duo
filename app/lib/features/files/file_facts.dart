import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart' show IndexQueries;

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';

/// The notes and canvases that link to a file or show it, each once, asked again as they change.
final fileUsesProvider = StreamProvider.autoDispose.family<List<VaultPath>, VaultPath>((ref, path) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const []);
  return watchIndex(ref, session.index, (index) async {
    final links = await index.backlinks(path);
    return {for (final link in links) link.source}.toList();
  }, const []);
});

/// A file as its folder lists it (its size and dates); null until listed.
final fileItemProvider = Provider.autoDispose.family<VaultItem?, VaultPath>(
  (ref, path) => ref.watch(vaultItemsProvider).value?.where((item) => item.path == path).firstOrNull,
);

/// "PNG picture", "MOV video", "ZIP file".
String kindText(VaultPath path) {
  final what = switch (path.kind) {
    VaultItemKind.image || VaultItemKind.drawing => 'picture',
    VaultItemKind.audio => 'recording',
    VaultItemKind.video => 'video',
    VaultItemKind.pdf => 'document',
    _ => 'file',
  };
  final type = path.extension.toUpperCase();
  return type.isEmpty ? '${what[0].toUpperCase()}${what.substring(1)}' : '$type $what';
}

/// When a file came: made, or changed where the system doesn't say.
String dateText(VaultItem item) => abbreviatedDate((item.created ?? item.modified).toLocal());

/// Opens the note or canvas at [path] in this tab.
void openUse(WidgetRef ref, VaultPath path) => ref
    .read(workspaceProvider.notifier)
    .open(path.kind == VaultItemKind.canvas ? CanvasDestination(path) : NoteDestination(path));

/// "480 × 300".
String pixelsText(Size size) => '${size.width.round()} × ${size.height.round()}';

/// A note that uses the file: its name, a link to it.
class FileUseLink extends ConsumerWidget {
  const FileUseLink({super.key, required this.path, this.onOpened});

  final VaultPath path;
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FTappable(
    key: ValueKey('file-use-${path.value}'),
    onPress: () {
      openUse(ref, path);
      onOpened?.call();
    },
    child: Text(
      path.stem,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.text.sm.medium.copyWith(color: context.theme.colors.primary),
    ),
  );
}
