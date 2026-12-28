import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/settings/settings.dart';
import '../services/services.dart';
import 'app_menus.dart';

/// The sidebar's quiet word of a newer version, under Settings (internal 1598: no pop-up): there is
/// one, how far its download is, or that a restart installs it. Nothing the rest of the time.
class SidebarUpdateRow extends ConsumerWidget {
  const SidebarUpdateRow({super.key});

  static bool shows(UpdateReport report) => switch (report.stage) {
    UpdateStage.found || UpdateStage.loading || UpdateStage.preparing || UpdateStage.ready => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(appUpdateProvider.select((u) => u.report));
    final (icon, label, end) = switch (report.stage) {
      UpdateStage.found => (FLucideIcons.download, 'Update Available', report.version),
      UpdateStage.loading => (FLucideIcons.download, 'Downloading', '${(report.fraction * 100).floor()}%'),
      UpdateStage.preparing => (FLucideIcons.download, 'Preparing Update', ''),
      UpdateStage.ready => (AppIcons.sync, 'Restart to Update', ''),
      _ => (null, '', ''),
    };
    if (icon == null) return const SizedBox.shrink();
    final color = context.tokens.link;
    return SidebarRowSlot(
      child: FSidebarItem(
        key: const Key('sidebar-update'),
        icon: Icon(icon, color: color),
        label: Row(
          spacing: context.tokens.gap / 2,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color),
              ),
            ),
            if (end.isNotEmpty) Text(end, style: context.text.xs.copyWith(color: color)),
          ],
        ),
        onPress: report.stage == UpdateStage.ready
            ? ref.read(appUpdateProvider.notifier).restart
            : () => openAppSettings(context, SettingsPage.about),
      ),
    );
  }
}
