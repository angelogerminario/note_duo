import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// The ways to a vault: a new one first, then the notes there are already, in a folder or a git
/// repository. One this device can't open is off and says why; [opening] is the kind being opened (it
/// spins, and nothing takes a tap meanwhile).
class VaultKinds extends StatelessWidget {
  const VaultKinds({super.key, required this.canPick, required this.onPick, this.opening});

  final bool canPick;
  final VaultKind? opening;
  final ValueChanged<VaultKind> onPick;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    VoidCallback? pick(VaultKind kind) => opening == null ? () => onPick(kind) : null;
    return Column(
      key: const Key('vault-kinds'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FButton(
          key: const Key('vault-kind-builtIn'),
          size: .lg,
          onPress: pick(VaultKind.builtIn),
          child: const Text('Create a Vault'),
        ),
        SizedBox(height: gap * 3),
        TileGroup(
          label: const Text('I already have notes'),
          children: [
            FTile(
              key: const Key('vault-kind-folder'),
              enabled: canPick,
              prefix: const Icon(FLucideIcons.folderOpen),
              title: const Text('Open a Folder'),
              subtitle: Text(canPick ? _folder : 'Not available on this device', maxLines: 2),
              suffix: opening == VaultKind.folder
                  ? const FCircularProgress(size: .sm)
                  : const Icon(FLucideIcons.chevronRight),
              onPress: pick(VaultKind.folder),
            ),
            FTile(
              key: const Key('vault-kind-git'),
              prefix: const GitHubMark(),
              title: const Text('Get from GitHub'),
              subtitle: const Text('Or another git server'),
              suffix: const Icon(FLucideIcons.chevronRight),
              onPress: pick(VaultKind.git),
            ),
          ],
        ),
      ],
    );
  }

  static String get _folder => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'Notes in Files or Obsidian',
    // Android asks for a permission next: said before it does.
    TargetPlatform.android => 'Works with Obsidian vaults. Needs access to all files.',
    _ => 'Works with Obsidian vaults',
  };
}
