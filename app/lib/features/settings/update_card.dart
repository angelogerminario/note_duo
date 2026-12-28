import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../platform/system_words.dart';
import '../../services/services.dart';
import 'whats_new_page.dart';

/// Settings › About's first card: which version there is, its download, and the restart that
/// installs it (internal 1598), each with its one button; what is new in it is behind another
/// ([onWhatsNew]).
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key, required this.onWhatsNew});

  final VoidCallback onWhatsNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(appUpdateProvider.select((u) => u.report));
    final updates = ref.read(appUpdateProvider.notifier);
    final next = 'Note Duo ${report.version}';
    final size = report.size > 0 ? fileSizeText(report.size) : null;
    final have = appVersion.isEmpty ? null : 'You have $appVersion';
    final checked = switch (report.checked) {
      final time? => 'Checked ${_whenChecked(context, time)}',
      null => null,
    };
    final version = appVersion.isEmpty
        ? null
        : 'Version $appVersion${SystemWords.here.experimental ? ' (experimental)' : ''}';
    String words(List<String?> parts) => parts.nonNulls.join(' · ');
    final (String title, String detail, Widget? button) = switch (report.stage) {
      // The size is of the download the app would make itself.
      UpdateStage.found when report.byHand => (
        '$next is available',
        words([have]),
        _button('update-install', 'Download', updates.install, primary: true),
      ),
      UpdateStage.found => (
        '$next is available',
        words([have, size]),
        _button('update-install', 'Update', updates.install, primary: true),
      ),
      UpdateStage.loading => (
        'Downloading $next',
        size == null ? fileSizeText(report.received) : '${fileSizeText(report.received)} of $size',
        _button('update-cancel', 'Cancel', updates.cancel),
      ),
      UpdateStage.preparing => ('Preparing $next', 'Checking the download', null),
      UpdateStage.ready => (
        '$next is ready',
        'Installs when you restart or quit',
        _button('update-restart', 'Restart', updates.restart, primary: true),
      ),
      UpdateStage.failed => (
        report.version.isEmpty ? 'Couldn’t check for updates' : 'Couldn’t update',
        report.offline
            ? 'No connection. Note Duo will try again later.'
            : 'See the Error Log. Note Duo will try again later.',
        _button('update-check', 'Try Again', updates.check),
      ),
      UpdateStage.checking => ('Checking for updates', words([have]), null),
      UpdateStage.current => (
        'Note Duo is up to date',
        words([version, checked]),
        _button('update-check', 'Check Now', updates.check),
      ),
      UpdateStage.idle => (
        'Note Duo',
        words([version, checked]),
        _button('update-check', 'Check Now', updates.check),
      ),
    };
    final gap = context.tokens.gap;
    return SettingsSection(
      children: [
        Column(
          key: const Key('update-card'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 1.5,
          children: [
            Row(
              spacing: gap * 1.5,
              children: [
                AppMark(size: 44 * context.tokens.scaling),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A phone's row is narrow, and a tile's texts are one line.
                      Text(title, style: context.text.sm.semiBold, maxLines: 3, softWrap: true),
                      if (detail.isNotEmpty)
                        Text(detail, style: context.text.mutedSm, maxLines: 5, softWrap: true),
                    ],
                  ),
                ),
                ?button,
              ],
            ),
            if (report.stage == UpdateStage.loading) FDeterminateProgress(value: report.fraction),
            if (report.stage == UpdateStage.preparing) const FProgress(),
            if (newsOf(report)?.lines.isNotEmpty ?? false)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _button('update-whats-new', 'What’s New', onWhatsNew),
              ),
          ],
        ),
      ],
    );
  }

  static String _whenChecked(BuildContext context, DateTime time) {
    final when = dayAndTime(time, DateTime.now(), use24Hour: context.use24Hour);
    return when.replaceFirst('Today', 'today').replaceFirst('Yesterday', 'yesterday');
  }

  static Widget _button(String key, String label, VoidCallback onPress, {bool primary = false}) => FButton(
    key: Key(key),
    variant: primary ? .primary : .outline,
    size: .sm,
    mainAxisSize: .min,
    onPress: onPress,
    child: Text(label),
  );
}

/// Whether the app looks for a newer version by itself.
class UpdateSwitch extends ConsumerWidget {
  const UpdateSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    footer: 'Checks once a day',
    children: [
      SettingsSwitch(
        switchKey: const Key('update-automatic'),
        icon: AppIcons.sync,
        title: 'Check for Updates',
        value: ref.watch(checkForUpdates.provider),
        onChanged: ref.read(appUpdateProvider.notifier).setAutomatic,
      ),
    ],
  );
}
