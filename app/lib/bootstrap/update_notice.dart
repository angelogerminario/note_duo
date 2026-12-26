import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/settings/settings.dart' show SettingsPage;
import '../services/services.dart';
import '../shell/app_menus.dart';

/// Says once that the app was updated, with a button to what is new (Settings › About ›
/// What's New; internal 1608). It is also what keeps the app's updates going while a
/// vault is open.
class UpdateNotice extends ConsumerStatefulWidget {
  const UpdateNotice({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends ConsumerState<UpdateNotice> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(appUpdateProvider.select((u) => u.updated), (_, updated) {
      if (updated == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _tell(updated));
    }, fireImmediately: true);
  }

  void _tell(({String version, String notes}) updated) {
    if (!mounted || ref.read(appUpdateProvider).updated != updated) return;
    ref.read(appUpdateProvider.notifier).told();
    final notices = Notices.of(context);
    final message = 'Updated to ${updated.version}';
    const key = Key('updated-notice');
    if (releaseLines(updated.notes).isEmpty) return notices.say(message, key: key);
    notices.offer(message, label: 'What’s New', onPress: _show, key: key);
  }

  void _show() {
    if (mounted) openAppSettings(context, SettingsPage.whatsNew);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
