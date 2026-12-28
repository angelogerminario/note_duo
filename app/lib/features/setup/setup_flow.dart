import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import '../../platform/device_calendars.dart';
import '../../platform/notifications.dart';
import '../../services/services.dart';
import 'look_pages.dart';
import 'permission_pages.dart';

/// The pages after the first vault is made: the default settings or the look by hand ([SetupStep.theme],
/// details), then a page for each thing the system has to allow and wasn't asked for. The page
/// shown is kept ([firstSetupProvider]), so a closed app goes on there. It ends by saving
/// [SetupStep.done]; the vault's screens take over.
class SetupFlow extends ConsumerStatefulWidget {
  const SetupFlow({super.key, required this.vault});

  final VaultSession vault;

  @override
  ConsumerState<SetupFlow> createState() => _SetupFlowState();
}

class _SetupFlowState extends ConsumerState<SetupFlow> {
  /// What is still to be asked for, read once.
  late final Future<Set<SetupStep>> _asks = _unasked();

  /// An answer is waited for, or the next page.
  var _busy = false;

  DevicePreferencesNotifier get _preferences => ref.read(devicePreferencesProvider.notifier);

  @override
  void initState() {
    super.initState();
    final step = ref.read(firstSetupProvider);
    // A vault that came with a look of its own, or can't keep one, isn't asked about it.
    final look = widget.vault.readOnly || ref.read(addedVaultProvider) == widget.vault.record.id;
    if (step == null || (step.index < SetupStep.notifications.index && !look)) return;
    // Closed on a permission's page: it may be answered since.
    unawaited(_goOn(from: step.index < SetupStep.notifications.index ? SetupStep.notifications : step));
  }

  /// What the system has a question for that nobody answered. A system that doesn't say isn't asked.
  Future<Set<SetupStep>> _unasked() async {
    Future<bool> check(Future<bool> Function() ask) async {
      try {
        return await ask().timeout(const Duration(seconds: 3));
      } on Object {
        return false;
      }
    }

    final notifications = ref.read(notificationsProvider), calendars = ref.read(deviceCalendarsProvider);
    final asked = ref.read(notifyAskedPreference.provider);
    final (notify, read) = await (
      check(() async => notifications.available && !asked && !await notifications.allowed()),
      check(() async => calendars.available && await calendars.access() == CalendarAccess.notAsked),
    ).wait;
    return {if (notify) SetupStep.notifications, if (read) SetupStep.calendars};
  }

  /// [first], then the first permission's page left at or after [from], or the end.
  Future<void> _goOn({required SetupStep from, Future<void> Function()? first}) async {
    if (_busy) return;
    _busy = true;
    if (first != null) setState(() {});
    try {
      await first?.call();
      final asks = await _asks;
      if (!mounted) return;
      await _show(
        [
              SetupStep.notifications,
              SetupStep.calendars,
            ].where((s) => s.index >= from.index && asks.contains(s)).firstOrNull ??
            SetupStep.done,
      );
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  // A step that can't be saved is reported by the preferences; the page changes all the same.
  Future<void> _show(SetupStep step) => _preferences.setSetupStep(step).catchError((Object _) {});

  Future<void> _notNow() => _goOn(
    from: SetupStep.calendars,
    first: () => _preferences.set(notifyLaterPreference, true).catchError((Object _) {}),
  );

  @override
  Widget build(BuildContext context) {
    final step = ref.watch(firstSetupProvider);
    void go(SetupStep step) => unawaited(_show(step));
    void ask(SetupStep from, [Future<void> Function()? first]) => unawaited(_goOn(from: from, first: first));
    final SetupStep? back = switch (step) {
      SetupStep.theme => SetupStep.simple,
      SetupStep.details => SetupStep.theme,
      _ => null,
    };
    final onBack = back == null ? null : () => go(back);
    final page = switch (step) {
      SetupStep.simple => SimplePage(
        onSimple: _busy ? null : () => ask(SetupStep.notifications),
        onCustomize: _busy ? null : () => go(SetupStep.theme),
      ),
      SetupStep.theme => ThemePage(onBack: onBack!, onNext: () => go(SetupStep.details)),
      SetupStep.details => DetailsPage(
        onBack: onBack!,
        onNext: _busy ? null : () => ask(SetupStep.notifications),
      ),
      SetupStep.notifications => NotificationsAsk(
        onContinue: _busy
            ? null
            : () => ask(SetupStep.calendars, () => ref.read(alertsProvider.notifier).allow()),
        onNotNow: _busy ? null : () => unawaited(_notNow()),
      ),
      SetupStep.calendars => CalendarsAsk(
        onContinue: _busy
            ? null
            : () => ask(SetupStep.done, () => ref.read(deviceCalendarsProvider).requestAccess()),
        onNotNow: _busy ? null : () => ask(SetupStep.done),
      ),
      SetupStep.done || null => const FScaffold(child: SizedBox()),
    };
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (popped, _) => popped ? null : onBack?.call(),
      child: page,
    );
  }
}
