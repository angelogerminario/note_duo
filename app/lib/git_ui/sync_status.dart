import 'dart:async';

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart' show SyncState;

import '../design/app_icons.dart';
import '../platform/background_task.dart';
import '../services/services.dart';
import 'sync_panel.dart';
import 'sync_words.dart';
import 'transfer_progress.dart';

/// A git vault's picture as the sync's button ([child], the cat, shows the state): its tooltip (hover)
/// says it in words ("Synced 2 minutes ago", said again each half minute) and the files waiting to be
/// saved; a press opens the sync panel.
class SyncStatusButton extends ConsumerStatefulWidget {
  const SyncStatusButton({super.key, required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  ConsumerState<SyncStatusButton> createState() => _SyncStatusButtonState();
}

class _SyncStatusButtonState extends ConsumerState<SyncStatusButton> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(syncStateProvider).value;
    // The line counts what waits to upload, the notes being edited too.
    final tip = s == null ? '' : syncStatusLine(s, DateTime.now());
    return FTooltip(
      // A tap opens the panel, which says it whole.
      longPress: false,
      tipBuilder: (context, _) => Text(tip),
      child: FButton.icon(
        key: const Key('git-sync-status'),
        variant: .ghost,
        style: .delta(iconContentStyle: .delta(padding: .value(widget.padding))),
        semanticsLabel: 'Sync: $tip',
        onPress: () => openSyncPanel(context),
        child: widget.child,
      ),
    );
  }
}

/// A row under the vault's name when the sync needs the user: conflicts, a refused account, a
/// rewritten history. Opens the sync panel.
class SyncAttentionRow extends ConsumerWidget {
  const SyncAttentionRow({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStateProvider).value;
    if (s == null || !syncNeedsAttention(s)) return const SizedBox.shrink();
    final n = s.conflicts.length;
    final title = n > 0
        ? (n == 1 ? '1 conflict' : '$n conflicts')
        : syncProblemTitle(s.problem!, DateTime.now());
    return Padding(
      padding: padding,
      child: FButton(
        key: const Key('git-attention'),
        variant: .outline,
        mainAxisAlignment: .start,
        prefix: Icon(
          n > 0 ? FLucideIcons.fileWarning : AppIcons.warning,
          color: context.theme.colors.destructive,
        ),
        suffix: const Icon(FLucideIcons.chevronRight),
        onPress: () => openSyncPanel(context),
        child: Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis)),
      ),
    );
  }
}

/// A longer download or upload in the sidebar, under the vault's name: its bar and how far it is;
/// opens the sync panel. The short ones of every few minutes never show (the cat shows
/// them): only one that has taken [patience], and then until the sync is done.
class SyncTransferRow extends ConsumerStatefulWidget {
  const SyncTransferRow({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  static const patience = Duration(seconds: 1);

  @override
  ConsumerState<SyncTransferRow> createState() => _SyncTransferRowState();
}

class _SyncTransferRowState extends ConsumerState<SyncTransferRow> {
  Timer? _wait;
  bool _long = false;

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _follow(SyncState? s) {
    if (s == null || !s.phase.isBusy) {
      _wait?.cancel();
      _wait = null;
      _long = false;
    } else if (s.progress != null) {
      _wait ??= Timer(SyncTransferRow.patience, () => setState(() => _long = true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(syncStateProvider).value;
    _follow(s);
    if (s == null || !_long) return const SizedBox(width: double.infinity);
    return Padding(
      key: const Key('sync-transfer'),
      padding: widget.padding,
      child: FTappable(
        onPress: () => openSyncPanel(context),
        semanticsLabel: 'Sync: ${syncStatusLine(s, DateTime.now())}',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: context.tokens.gap / 2,
            children: [
              Text(
                syncStatusLine(s, DateTime.now()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.mutedXs,
              ),
              ShareBar(s.progress?.fraction),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tells the open vault's sync when the app comes and goes: back on screen, a check when it's due;
/// leaving it, the changes are committed and pushed, with time asked of iOS to finish
/// ([BackgroundTasks]).
class SyncLifecycle extends ConsumerStatefulWidget {
  const SyncLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SyncLifecycle> createState() => _SyncLifecycleState();
}

class _SyncLifecycleState extends ConsumerState<SyncLifecycle> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _shown, onHide: _hidden);
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  void _shown() => ref.read(vaultSyncProvider)?.setActive(true);

  void _hidden() {
    final sync = ref.read(vaultSyncProvider);
    if (sync == null) return;
    unawaited(_push(sync, ref.read(backgroundTasksProvider)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A top-level function: nothing of the widget's state is held while iOS waits.
Future<void> _push(VaultSync sync, BackgroundTasks tasks) async {
  // An encrypted vault's files can't be read while the phone is locked (Data Protection):
  // the next foreground sync takes the changes.
  if (sync.state.isEncrypted && !await tasks.canReadFiles()) {
    sync.setActive(false);
    return;
  }
  await tasks.run('Git sync', () => sync.syncBeforeBackground().catchError((Object _) {}));
}

/// For tests: the push the app does when it leaves the screen.
@visibleForTesting
Future<void> pushBeforeBackground(VaultSync sync, BackgroundTasks tasks) => _push(sync, tasks);
