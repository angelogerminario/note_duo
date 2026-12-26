import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../planner_data/planner_data.dart';
import '../services/services.dart';
import 'app_screen.dart';
import 'shell_state.dart';

/// Keeps the notifications planned while a vault's screens are up ([alertsProvider]), and takes a
/// tap on one to its screen: To-do for a to-do, Calendar for the rest. The screen then opens what
/// it is about. One of another vault's only opens the app.
class AlertScreens extends ConsumerStatefulWidget {
  const AlertScreens({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AlertScreens> createState() => _AlertScreensState();
}

class _AlertScreensState extends ConsumerState<AlertScreens> {
  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(alertsProvider, (_, _) {})
      ..listenManual(alertTapProvider, (_, tap) => _tapped(tap));
    // One that opened the app came before these screens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tapped(ref.read(alertTapProvider));
    });
  }

  void _tapped(AlertTap? tap) {
    if (tap == null) return;
    if (tap.vault != ref.read(openVaultIdProvider)) return ref.read(alertTapProvider.notifier).taken();
    ref.read(appScreenProvider.notifier).go(tap.kind == AlertKind.todo ? AppScreen.todo : AppScreen.calendar);
    ref.read(shellProvider.notifier).showPage();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
