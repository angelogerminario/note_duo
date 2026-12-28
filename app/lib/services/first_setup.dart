import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_preferences.dart';

/// The pages after the first vault is made, in their order: how the app is set up, the look by hand,
/// then what the system has to allow.
enum SetupStep { simple, theme, details, notifications, calendars, done }

/// The page the first setup is on, kept so that it goes on there after the app was closed; null: it
/// never began (the app was used before there was one).
const _setupStep = Preference<SetupStep?>('setup.step', _saved, encode: _name);

// A step this version doesn't know is one it can't show.
SetupStep? _saved(Object? saved) =>
    saved is String ? SetupStep.values.asNameMap()[saved] ?? SetupStep.done : null;

String? _name(SetupStep? step) => step?.name;

/// The first setup's page to show before the vault's screens; null: none.
final firstSetupProvider = Provider<SetupStep?>((ref) {
  final step = ref.watch(_setupStep.provider);
  return step == SetupStep.done ? null : step;
});

extension FirstSetup on DevicePreferencesNotifier {
  /// The first launch's page shows: the setup follows the vault made there. Not on a device that has
  /// settings already: it had a vault before.
  Future<void> beginSetup() => change((p) {
    if (p.get(_setupStep) != null) return p;
    return p.withValue(_setupStep, p.json.isEmpty ? SetupStep.simple : SetupStep.done);
  });

  Future<void> setSetupStep(SetupStep step) => set(_setupStep, step);
}
