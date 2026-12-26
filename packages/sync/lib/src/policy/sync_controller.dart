// Git sync for one vault: when to commit, check, pull and push, and the state the UI shows. The
// cycle is in sync_cycle.dart, what the user can do besides syncing in sync_actions.dart,
// encryption in sync_encryption.dart.
//
// Timing:
// - changes are committed `commitDelay` (10 s) after the last edit;
// - the remote is checked at most every `checkInterval` (30 s) while the app is active (60 s
//   after 5 minutes without edits), right away when the vault opens, when the app comes back
//   to the foreground (if the last check is older than the interval) and when the network
//   comes back, and once more when the app goes to the background; never in the background;
// - failures back off: the server's Retry-After, else 30 s, 1, 2, 4… minutes up to 10;
// - the Sync button ignores intervals and backoff.
//
// One timer for the next check and one for the pending commit; repository work runs one
// operation at a time ([SyncController._exclusive]). Time comes from package:clock, so tests
// drive the loop with fake_async.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:vault/vault.dart';

import '../git/git_backend.dart';
import '../git/git_crypt_filter.dart';
import '../git/git_errors.dart';
import '../git/git_types.dart';
import '../merge/text_merge.dart' show MergeSide;
import 'content_merger.dart';
import 'sync_host.dart';
import 'sync_messages.dart';
import 'sync_settings.dart';
import 'sync_state.dart';

part 'sync_actions.dart';
part 'sync_cycle.dart';
part 'sync_encryption.dart';

/// Why a sync is asked for.
enum SyncReason { vaultOpened, foreground, scheduled, manual, network }

/// The vault names an account whose token isn't on this device.
final class SyncAccountMissing implements Exception {
  const SyncAccountMissing();
  @override
  String toString() => 'SyncAccountMissing';
}

final class SyncController {
  /// How long after the last edit the list of what waits to upload is refreshed.
  static const pendingDelay = Duration(seconds: 2);

  SyncController({
    required this.repository,
    required GitVaultSettings settings,
    required this.vault,
    VaultKeyStore? keys,
    this.accounts = const NoAccounts(),
    this.workspace = const NoWorkspace(),
    this.network = const AlwaysOnline(),
    this.merger = const VaultContentMerger(),
    this.unknownDevice = 'another device',
    this.onTrouble,
  })  : keys = keys ?? MemoryVaultKeyStore(),
        _settings = settings;

  /// The vault folder's working copy. The controller owns it: [stop] closes it.
  final GitBackend repository;

  /// The same folder, as the app reads and writes it (conflict copies, restores, backups).
  final Vault vault;
  final VaultKeyStore keys;
  final SyncAccounts accounts;
  final SyncWorkspace workspace;
  final NetworkMonitor network;
  final GitContentMerger merger;

  /// Names the other side in conflict copies when its commit doesn't say.
  final String unknownDevice;

  /// Hears of what went wrong, for the app's error log.
  final void Function(Object error, StackTrace stack, String during)? onTrouble;

  String get folder => repository.folder;
  GitVaultSettings get settings => _settings;

  // State the UI sees (SyncState).
  GitVaultSettings _settings;
  SyncPhase _phase = SyncPhase.idle;
  GitProgress? _progress;
  SyncProblem? _problem;
  DateTime? _lastSync, _nextCheck;
  int _unpushed = 0;
  List<String> _leftOut = const [], _tooBig = const [];
  List<GitChange> _pending = const [];
  final _notices = <SyncNotice>[];
  List<ConflictItem> _conflicts = const [];
  List<CommitSummary> _recent = const [];
  bool _shallow = false, _encrypted = false;
  int _lastNoticeId = 0;

  // The loop.
  bool _active = true, _started = false, _stopped = false;
  DateTime _lastNetworkAttempt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastEdit = clock.now();
  int _failures = 0;
  DateTime? _pausedUntil;
  Timer? _commitTimer, _checkTimer, _pendingTimer;
  StreamSubscription<VaultChange>? _vaultChanges;
  StreamSubscription<NetworkPath>? _networkChanges;
  NetworkPath _network = const NetworkPath();
  Future<void> _tail = Future.value();
  Future<void>? _queuedCycle;
  SyncReason _queuedReason = SyncReason.scheduled;

  // Exchange flags.
  /// A push without a token was refused: don't retry until an account is picked.
  bool _uploadRefusedWithoutToken = false;

  /// The user chose "Merge Anyway" after the remote's history was rewritten.
  bool _acceptsRewrittenRemote = false;

  /// Our last known remote commit before a rewrite, until the user decides.
  GitId? _rewrittenFrom;

  SyncState get state => SyncState(
        settings: _settings,
        phase: _phase,
        progress: _progress,
        problem: _problem,
        lastSync: _lastSync,
        nextCheck: _nextCheck,
        unpushedCount: _unpushed,
        pendingChanges: _pending,
        notices: List.unmodifiable(_notices),
        conflicts: _conflicts,
        recentCommits: _recent,
        isShallow: _shallow,
        isEncrypted: _encrypted,
        leftOut: _leftOut,
        tooBig: _tooBig,
      );

  /// A new state after every change (several changes in one event-loop turn come as one).
  Stream<SyncState> get states => _states.stream;
  final _states = StreamController<SyncState>.broadcast();
  bool _emitting = false;

  void _changed() {
    if (_emitting || _states.isClosed) return;
    _emitting = true;
    scheduleMicrotask(() {
      _emitting = false;
      if (!_states.isClosed) _states.add(state);
    });
  }

  // Lifecycle.

  /// Unlocks encryption when the key is here, finishes a checkout a crash interrupted,
  /// follows the vault and the network, and syncs. Call once.
  Future<void> start() async {
    if (_started || _stopped) return;
    _started = true;
    _network = network.current;
    _networkChanges = network.changes.listen(_networkChanged);
    _vaultChanges = vault.changes.listen((_) => noteLocalChange());
    await _exclusive(() async {
      await _prepareEncryption();
      if (_problem is! SyncEncryptionLocked) {
        try {
          await repository.recoverInterruptedCheckout(merger: merger, copyName: _copyName(_settings.deviceName));
        } on Object {
          // The next cycle reports what's wrong.
        }
      }
      await _refreshLocalState();
    });
    if (_problem is SyncEncryptionLocked) {
      _schedule();
    } else {
      unawaited(_request(SyncReason.vaultOpened));
    }
  }

  /// Stops the loop, commits what's left and closes the repository.
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _pendingTimer?.cancel();
    _commitTimer?.cancel();
    _checkTimer?.cancel();
    await _vaultChanges?.cancel();
    await _networkChanges?.cancel();
    await workspace.saveAll();
    await _exclusive(() async {
      try {
        await _commitLocal();
      } on Object {
        // Left for the next start.
      }
      await repository.close();
    });
    await _states.close();
  }

  /// The app became active or inactive (no checks while inactive).
  void setActive(bool active) {
    final was = _active;
    _active = active;
    if (!active || was) return;
    // Someone is here again: no long wait for a connection that may well be back.
    if (_problem is SyncOffline || _problem is SyncServerTrouble) _pausedUntil = null;
    unawaited(_request(SyncReason.foreground));
  }

  /// Saves the settings; a new account or remote clears the problem and syncs.
  Future<void> updateSettings(GitVaultSettings next) async {
    final old = _settings;
    if (next == old) return;
    _settings = next;
    _changed();
    await next.save(folder);
    if (next.remoteUrl != old.remoteUrl || next.branch != old.branch) {
      await _exclusive(() => repository.setRemote(next.remoteUrl, branch: next.branch));
    }
    if (next.accountId != old.accountId || next.remoteUrl != old.remoteUrl) {
      _uploadRefusedWithoutToken = false;
      _problem = null;
      _failures = 0;
      _pausedUntil = null;
      unawaited(_request(SyncReason.manual));
    } else {
      _schedule();
    }
  }

  void dismissNotice(int id) {
    _notices.removeWhere((n) => n.id == id);
    _changed();
  }

  void dismissAllNotices() {
    _notices.clear();
    _changed();
  }

  void _post(SyncNotice Function(int id, DateTime date) make) {
    _notices.add(make(++_lastNoticeId, clock.now()));
    _changed();
  }

  // Triggers.

  /// A file changed: commit after `commitDelay` seconds of quiet. The controller follows the
  /// vault's changes itself; call this for writes that don't go through it.
  void noteLocalChange() {
    if (_stopped) return;
    _lastEdit = clock.now();
    // The list of what waits to upload follows the edits before they're committed.
    _pendingTimer?.cancel();
    _pendingTimer = Timer(pendingDelay, () => unawaited(_exclusive(_refreshPending)));
    _commitTimer?.cancel();
    _commitTimer = Timer(Duration(seconds: _settings.commitDelay), () {
      _commitTimer = null;
      if (_stopped) return;
      unawaited(_exclusive(() async {
        try {
          await _commitLocal();
        } on Object {
          // The next cycle reports it.
        }
        await _refreshLocalState();
      }).whenComplete(_schedule));
    });
  }

  /// The Sync button: now, ignoring intervals and backoff. Completes when the cycle has.
  Future<void> syncNow() {
    _pausedUntil = null;
    _failures = 0;
    return _request(SyncReason.manual);
  }

  /// The app is going to the background: commit and push what's there.
  Future<void> syncBeforeBackground() {
    _active = false;
    _commitTimer?.cancel();
    _commitTimer = null;
    return _request(SyncReason.manual);
  }

  Future<void> _request(SyncReason reason) {
    if (_stopped) return Future.value();
    // Auto sync off: only the Sync button talks to the remote (changes are still committed).
    final auto = _settings.autoSync;
    switch (reason) {
      case SyncReason.manual:
        return _requestCycle(reason);
      case SyncReason.vaultOpened:
        if (auto) return _requestCycle(reason);
      case SyncReason.foreground:
        if (auto && clock.now().difference(_lastNetworkAttempt) >= Duration(seconds: _settings.checkInterval)) {
          return _requestCycle(reason);
        }
      case SyncReason.network:
        if (auto && _active) return _requestCycle(reason);
      case SyncReason.scheduled:
        break;
    }
    _schedule();
    return Future.value();
  }

  void _networkChanged(NetworkPath path) {
    final better = path.available && (!_network.available || (_network.expensive && !path.expensive));
    _network = path;
    if (better && (_problem is SyncOffline || _problem is SyncWaitingForWifi || _problem is SyncServerTrouble)) {
      _pausedUntil = null;
      unawaited(_request(SyncReason.network));
    }
  }

  // The loop.

  /// The wait between checks: 60 s once nothing was edited for 5 minutes.
  Duration get _interval {
    final base = max(_settings.checkInterval, 30);
    final idle = clock.now().difference(_lastEdit) > const Duration(minutes: 5);
    return Duration(seconds: idle ? max(base, 60) : base);
  }

  /// Arms the check timer for the next due time (one timer, replaced each time).
  void _schedule() {
    _checkTimer?.cancel();
    _checkTimer = null;
    if (!_started || _stopped || _queuedCycle != null) return;
    var due = _lastNetworkAttempt.add(_interval);
    final paused = _pausedUntil;
    if (paused != null && paused.isAfter(due)) due = paused;
    _nextCheck = due;
    _changed();
    final wait = due.difference(clock.now());
    _checkTimer = Timer(wait.isNegative ? Duration.zero : wait, _checkDue);
  }

  void _checkDue() {
    _checkTimer = null;
    if (_stopped) return;
    if (_active && _settings.autoSync && !(_problem?.isBlockedOnUser ?? false)) {
      unawaited(_requestCycle(SyncReason.scheduled));
    } else {
      // Armed again by the app coming back, a sync or a settings change.
      _nextCheck = null;
      _changed();
    }
  }

  /// One cycle at a time: a request while one waits joins it, one while it runs queues the next.
  Future<void> _requestCycle(SyncReason reason) {
    final queued = _queuedCycle;
    if (queued != null) {
      if (reason == SyncReason.manual) _queuedReason = reason;
      return queued;
    }
    _checkTimer?.cancel();
    _checkTimer = null;
    _queuedReason = reason;
    final cycle = _exclusive(() {
      _queuedCycle = null;
      return _runCycle(_queuedReason);
    });
    _queuedCycle = cycle;
    return cycle;
  }

  /// Runs [body] after every repository operation before it has finished.
  Future<T> _exclusive<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  void _setPhase(SyncPhase phase) {
    _phase = phase;
    _progress = null;
    _changed();
  }

  static ConflictCopyName _copyName(String device) => (path) => ConflictCopy.name(path, device);
}
