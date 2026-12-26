import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';
import '../../services/services.dart';
import 'cal_state.dart';
import 'event_detail.dart';

/// Over the Calendar: a notification tapped brings its day, and its event's details once the
/// event is read (at launch the notes may not be yet).
class TappedAlert extends ConsumerStatefulWidget {
  const TappedAlert({super.key, required this.state, required this.child});

  final CalState state;
  final Widget child;

  @override
  ConsumerState<TappedAlert> createState() => _TappedAlertState();
}

class _TappedAlertState extends ConsumerState<TappedAlert> {
  /// How long an event is waited for: one gone meanwhile leaves the day.
  static const patience = Duration(seconds: 10);

  AlertTap? _waiting;
  Timer? _giveUp;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_look);
    ref.listenManual(alertTapProvider, (_, tap) => _tapped(tap));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tapped(ref.read(alertTapProvider));
    });
  }

  @override
  void didUpdateWidget(TappedAlert old) {
    super.didUpdateWidget(old);
    if (old.state == widget.state) return;
    old.state.removeListener(_look);
    widget.state.addListener(_look);
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    widget.state.removeListener(_look);
    super.dispose();
  }

  void _tapped(AlertTap? tap) {
    if (tap == null || tap.kind == AlertKind.todo || tap.vault != ref.read(openVaultIdProvider)) return;
    // Not while the provider tells its listeners.
    Future.microtask(() {
      if (!mounted || ref.read(alertTapProvider) != tap) return;
      ref.read(alertTapProvider.notifier).taken();
      final state = widget.state;
      state.selectDay(tap.day);
      if (tap.id.isEmpty) return;
      _waiting = tap;
      _giveUp?.cancel();
      _giveUp = Timer(patience, () => _waiting = null);
      _look();
    });
  }

  void _look() {
    final tap = _waiting;
    if (tap == null) return;
    final found = widget.state.on(tap.day).where((o) => o.event.id == tap.id).firstOrNull;
    if (found == null) return;
    _waiting = null;
    _giveUp?.cancel();
    // After this frame: the state may be telling its listeners of a change.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) openDetailPanel(context, found);
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
