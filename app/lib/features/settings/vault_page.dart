import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show showPlannerFilesPreference;
import '../../services/services.dart';
import 'new_things.dart';
import 'vault_rows.dart';
import 'writing_guide_row.dart';

/// Settings › Current Vault › Vault: which vault it is; where new notes, attachments and drawings
/// go ([NewThingsSection], kept in the vault); whether the Files list shows `Events/` and
/// `To-do.md` (this device's); whether the vault has the writing guide. A phone's page, called Folders, leaves the vault out ([card]): the
/// list it opens from has it at its top.
class VaultPage extends ConsumerWidget {
  const VaultPage({super.key, this.card = true});

  final bool card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(openVaultProvider).value;
    if (session == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 3,
      children: [
        if (card) VaultCard(session: session),
        const NewThingsSection(),
        _PictureChoice(session.record),
        SettingsSection(
          title: 'Files List',
          footer: 'Calendar and To-do always show them. This setting applies to this device only.',
          children: [
            SettingsSwitch(
              switchKey: const Key('show-planner-files'),
              icon: AppIcons.show,
              title: 'Show Events and To-do.md',
              value: ref.watch(showPlannerFilesPreference.provider),
              onChanged: (show) => unawaited(
                ref.read(devicePreferencesProvider.notifier).set(showPlannerFilesPreference, show),
              ),
            ),
          ],
        ),
        const WritingGuideSection(),
      ],
    );
  }
}

/// The vault's picture: the cat or its name's pattern, on this device.
class _PictureChoice extends ConsumerWidget {
  const _PictureChoice(this.record);

  final VaultRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patterns = ref.watch(vaultPatternsPreference.provider);
    return SettingsSection(
      children: [
        SettingsChoice<VaultFace>(
          id: 'vault-face',
          icon: AppIcons.picture,
          title: 'Picture',
          value: patterns.contains(record.id) ? VaultFace.pattern : VaultFace.cat,
          values: VaultFace.values,
          label: (face) => face.label,
          onChanged: (face) => unawaited(
            ref
                .read(devicePreferencesProvider.notifier)
                .set(
                  vaultPatternsPreference,
                  face == VaultFace.pattern ? {...patterns, record.id} : patterns.difference({record.id}),
                ),
          ),
        ),
      ],
    );
  }
}
