import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart' show WritingGuide;

import '../../design/design.dart';
import '../../services/services.dart';

/// Whether the app keeps its writing guide ([WritingGuide]) in the open vault: kept in `.noteduo/vault.json`,
/// so every device does the same.
class WritingGuideSection extends ConsumerStatefulWidget {
  const WritingGuideSection({super.key});

  @override
  ConsumerState<WritingGuideSection> createState() => _WritingGuideSectionState();
}

class _WritingGuideSectionState extends ConsumerState<WritingGuideSection> {
  String? _error;

  Future<void> _set(bool on) async {
    String? error;
    try {
      await ref.read(vaultConfigProvider.notifier).setWritingGuide(on: on);
    } on Object catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(vaultConfigProvider);
    final readOnly = ref.watch(openVaultProvider.select((s) => s.value?.readOnly ?? true));
    if (config == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 1.5,
      children: [
        SettingsSection(
          footer:
              'A hidden file that shows other programs how to write notes, canvases and events for '
              'Note Duo. Synced with this vault',
          children: [
            SettingsSwitch(
              switchKey: const Key('writing-guide'),
              icon: FLucideIcons.bookOpenText,
              title: 'Writing Guide',
              value: config.writingGuide,
              onChanged: readOnly ? null : (on) => unawaited(_set(on)),
            ),
          ],
        ),
        if (_error case final error?) ErrorAlert(title: 'Couldn’t change the writing guide', message: error),
      ],
    );
  }
}
