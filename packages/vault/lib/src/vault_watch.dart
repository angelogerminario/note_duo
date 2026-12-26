part of 'vault.dart';

// Change reporting (internal ALTERNATIVES 5): our own operations are reported at once and
// recorded in the snapshot; external edits are found by diffing snapshots, on a timer, on a
// "look soon" hint from the file presenter (iOS has no Directory.watch), or on demand.

extension VaultWatching on Vault {
  /// Changes, for any number of listeners. The first listener starts the watcher.
  Stream<VaultChange> get changes => _changes.stream;

  bool get isWatching => _watching;

  /// Starts looking for external changes (nothing if it's already looking).
  void startWatching() {
    if (_watching) return;
    _watching = true;
    _serial(() async {
      if (_watching) _snapshot = await takeSnapshot(fs);
    });
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (!_seldom || ++_ticks % Vault.seldom == 0) pollNow();
    });
  }

  void stopWatching() {
    _watching = false;
    _pollTimer?.cancel();
    _hintTimer?.cancel();
    _pollTimer = _hintTimer = null;
    _snapshot = null;
  }

  /// The app is hidden ([hidden]): the timer looks less often ([Vault.seldom]). On show again it looks
  /// at once.
  void watchSeldom(bool hidden) {
    if (hidden == _seldom) return;
    _seldom = hidden;
    _ticks = 0;
    if (!hidden && _watching) pollNow();
  }

  /// Look for external changes now (the app came back to the foreground).
  Future<void> pollNow() => _serial(() async {
        final old = _snapshot;
        if (old == null) return;
        final next = await takeSnapshot(fs);
        _snapshot = next;
        final found = diffSnapshots(old, next);
        if (found.length > Vault.rescanThreshold) {
          _emit(const VaultRescanNeeded());
        } else {
          found.forEach(_emit);
        }
      });

  /// "Something changed in the folder": look soon (debounced). The file presenter calls this;
  /// it reports our own writes too, which the snapshot already has.
  void hint() {
    if (!_watching || (_hintTimer?.isActive ?? false)) return;
    _hintTimer = Timer(const Duration(milliseconds: 150), pollNow);
  }

  /// Stops watching and ends [changes].
  Future<void> close() async {
    stopWatching();
    await _serial(() async {});
    await _changes.close();
  }

  void _emit(VaultChange change) {
    if (!_changes.isClosed) _changes.add(change);
  }

  /// Reports one of our own changes and keeps the snapshot in step, so the next look doesn't
  /// report it again: [removed] drops a path and its subtree, [added] re-stamps paths and
  /// their subtrees.
  Future<void> _recordOwn(VaultChange change,
      {VaultPath? removed, List<VaultPath> added = const []}) async {
    final snap = _snapshot;
    if (snap != null) {
      if (removed != null) snap.removeWhere((p, _) => p.isWithin(removed));
      for (final path in added) {
        snap.addAll(await stampsOf(fs, path));
      }
    }
    _emit(change);
  }
}
