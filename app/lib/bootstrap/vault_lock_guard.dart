import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/device_auth.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import '../shell/mac_menu_bar.dart';

/// The open vault's lock in the app: follows the app's states (inactive covers, the background
/// locks after the chosen delay) and asks for Face ID when the vault is locked with the app in
/// front. [VaultLockLayer] draws the cover.
class VaultLockGuard extends ConsumerStatefulWidget {
  const VaultLockGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<VaultLockGuard> createState() => _VaultLockGuardState();
}

class _VaultLockGuardState extends ConsumerState<VaultLockGuard> {
  late final AppLifecycleListener _lifecycle;

  VaultLock get _lock => ref.read(vaultLockProvider.notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // On a computer the app is inactive whenever another app is in front: not covered then.
      onInactive: SystemWords.here.isDesktop ? null : () => _lock.didBecomeInactive(),
      onHide: () => _lock.didEnterBackground(),
      onResume: () {
        _lock.didBecomeActive();
        _askIfLocked();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _askIfLocked());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _askIfLocked() {
    final phase = SchedulerBinding.instance.lifecycleState;
    if (!mounted || (phase != null && phase != AppLifecycleState.resumed)) return;
    if (ref.read(vaultLockProvider).isLocked) unawaited(_lock.unlockOnItsOwn());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(vaultLockProvider.select((s) => s.isLocked), (was, locked) {
      if (locked && was != true) _askIfLocked();
    });
    ref.watch(vaultLockProvider); // kept while the vault is open
    return widget.child;
  }
}

/// Covers the open vault while it's locked, and while the app is inactive or in the background
/// with the lock on (the app switcher's snapshot). It sits above the Navigator and the panels
/// (the app's builder), so it hides the screens pushed over the vault (Settings) too. Under
/// it the app stays built (tabs, scroll positions) but takes no focus, taps or animation.
class VaultLockLayer extends ConsumerWidget {
  const VaultLockLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(openVaultProvider.select((s) => s.value?.record.name));
    final lock = name == null ? null : ref.watch(vaultLockProvider);
    final covered = lock != null && lock.isCovered;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: covered,
          child: TickerMode(
            enabled: !covered,
            child: MenusCovered(covered: lock != null && (lock.isLocked || lock.isPending), child: child),
          ),
        ),
        if (covered) _Cover(vaultName: name!, lock: lock),
      ],
    );
  }
}

class _Cover extends ConsumerWidget {
  const _Cover({required this.vaultName, required this.lock});

  final String vaultName;
  final VaultLockState lock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final colors = context.theme.colors;
    final biometry = ref.watch(biometryProvider).value ?? Biometry.none;
    return ColoredBox(
      key: const Key('vault-lock-cover'),
      color: colors.background,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.encrypted, size: 44, color: colors.primary),
              SizedBox(height: gap * 1.5),
              Text(vaultName, style: context.text.heading),
              if (lock.isLocked) ...[
                SizedBox(height: gap * 2),
                FButton(
                  key: const Key('app-lock-unlock'),
                  mainAxisSize: .min,
                  prefix: Icon(biometryIcon(biometry)),
                  onPress: lock.isAuthenticating
                      ? null
                      : () => unawaited(ref.read(vaultLockProvider.notifier).unlock()),
                  child: Text('Unlock with ${biometryName(biometry)}'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
