import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../platform/device_auth.dart';
import '../../platform/system_words.dart';
import '../../services/services.dart';

/// Settings › Current Vault › Lock with Face ID: the switch (Face ID or the passcode confirms each
/// change), how long the app may stay in the background before it asks again, what it does.
class VaultLockPage extends ConsumerStatefulWidget {
  const VaultLockPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<VaultLockPage> createState() => _VaultLockPageState();
}

class _VaultLockPageState extends ConsumerState<VaultLockPage> {
  var _working = false;
  var _refused = false;

  Future<void> _change(Future<bool> Function(VaultLock lock) change) async {
    setState(() {
      _working = true;
      _refused = false;
    });
    final changed = await change(ref.read(vaultLockProvider.notifier));
    if (mounted) {
      setState(() {
        _working = false;
        _refused = !changed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final lock = ref.watch(vaultLockProvider);
    final biometry = ref.watch(biometryProvider).value ?? Biometry.none;
    final can = ref.watch(canAuthenticateProvider).value ?? false;
    final name = biometryName(biometry);
    final words = SystemWords.here;
    // In a sentence: "Face ID", "the passcode".
    final asked = biometry == Biometry.none ? 'the ${words.passcode}' : name;
    final enabled = lock.settings.isEnabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        PanelTitle('Vault Lock', onBack: widget.onBack),
        SettingsSection(
          title: 'This Device',
          footer: !can
              ? words.cannotLock
              : enabled
              ? 'This vault asks for $asked when Note Duo opens, when you switch to it, and after Note Duo '
                    'has been in the background for the chosen time. '
                    '${biometry == Biometry.none ? '' : 'Your device ${words.passcode} works too. '}It’s also hidden in the app switcher.'
              : 'Ask for $asked before showing this vault. Works for any vault, encrypted or not. Only this '
                    '${words.deviceName} is affected.',
          children: [
            SettingsSwitch(
              switchKey: const Key('vault-lock-switch'),
              icon: biometryIcon(biometry),
              title: 'Lock with $name',
              value: enabled,
              onChanged: !can || _working ? null : (v) => unawaited(_change((lock) => lock.setEnabled(v))),
            ),
            if (enabled)
              SettingsChoice<int>(
                id: 'vault-lock-delay',
                icon: FLucideIcons.timer,
                title: 'Require',
                value: lock.settings.requireAfter,
                values: VaultLockSettings.delayChoices,
                label: lockDelayName,
                itemId: (d) => '$d',
                onChanged: (d) => unawaited(_change((lock) => lock.setRequireAfter(d))),
              ),
          ],
        ),
        if (_refused)
          const ErrorAlert(title: 'Couldn’t confirm it’s you', message: 'The setting wasn’t changed.'),
      ],
    );
  }
}
