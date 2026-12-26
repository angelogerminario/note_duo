part of 'sync_controller.dart';

// One sync cycle: save open documents → commit → check the remote → download + merge (open
// documents merged in memory, so typing never stops) → upload. A push the remote rejected
// because another device pushed first is retried after merging again.

extension _Cycle on SyncController {
  /// Commits whatever changed. Returns whether a commit was made.
  Future<bool> _commitLocal() async {
    if (_problem is SyncEncryptionLocked) return false;
    final idle = _phase == SyncPhase.idle;
    if (idle) _setPhase(SyncPhase.committing);
    try {
      final changes = await repository.status();
      if (changes.isEmpty) return false;
      final message = SyncMessages.commit(changes, _settings.deviceName, encrypted: _encrypted);
      return await repository.commitWorkTree(message, _settings.author) != null;
    } finally {
      if (idle) _setPhase(SyncPhase.idle);
    }
  }

  // Local state.

  Future<void> _refreshLocalState() async {
    if (_problem is SyncEncryptionLocked) return;
    await _refreshPending(notify: false);
    try {
      _unpushed = await repository.unpushedCount();
      _recent = await repository.recentCommits(limit: 30);
      _shallow = await repository.isShallow();
      if (repository case final LeavesFilesOut files) {
        _leftOut = await files.leftOut();
        _tooBig = await files.tooBig();
      }
    } on Object {
      // Shown as they were.
    }
    await _refreshConflicts();
    _changed();
  }

  /// What waits to upload ([SyncState.pendingChanges]).
  Future<void> _refreshPending({bool notify = true}) async {
    if (_stopped || _problem is SyncEncryptionLocked) return;
    try {
      _pending = await repository.notUploaded();
    } on GitEncryptionLost catch (e) {
      _pending = const [];
      _problem = SyncEncryptionLost(e.path);
    } on Object {
      _pending = const [];
    }
    if (notify) _changed();
  }

  Future<void> _refreshConflicts() async {
    final List<VaultItem> items;
    try {
      items = await vault.allItems();
    } on Object {
      return;
    }
    final paths = {for (final item in items) item.path.key};
    final found = <ConflictItem>[
      for (final item in items)
        if (!item.isFolder)
          if (ConflictCopy.parse(item.path.value) case final parsed? when paths.contains(nfc(parsed.originalPath)))
            ConflictItem(
                copyPath: item.path.value, notePath: parsed.originalPath, device: parsed.device, date: parsed.date),
    ]..sort((a, b) => a.copyPath.compareTo(b.copyPath));
    _conflicts = found;
  }

  /// Never throws: what goes wrong becomes the state's problem.
  Future<void> _runCycle(SyncReason reason) async {
    try {
      if (_problem is SyncEncryptionLocked) {
        // The key may have arrived (iCloud Keychain) since; only when the user is there.
        if (reason == SyncReason.scheduled || reason == SyncReason.network) return;
        _problem = null;
        await _prepareEncryption();
        if (_problem is SyncEncryptionLocked) return;
      }
      await workspace.saveAll();
      try {
        await _commitLocal();
      } on GitEncryptionLost catch (e) {
        _problem = SyncEncryptionLost(e.path);
        return await _refreshLocalState();
      } on Object catch (e, st) {
        _problem = SyncCommitFailed(e);
        onTrouble?.call(e, st, 'saving changes to the history');
      }
      final paused = _pausedUntil;
      if (reason != SyncReason.manual && paused != null && paused.isAfter(clock.now())) {
        await _refreshLocalState();
        return;
      }
      final path = network.current;
      _lastNetworkAttempt = clock.now();
      if (!path.available || (path.expensive && !_settings.syncOnCellular)) {
        _problem = path.available ? const SyncWaitingForWifi() : const SyncOffline();
        await _refreshLocalState();
        return;
      }
      try {
        final uploaded = await _exchange();
        _lastSync = clock.now();
        _problem = uploaded ? null : const SyncReadOnly();
        _failures = 0;
        _pausedUntil = null;
        final account = _settings.accountId;
        if (account != null) accounts.markWorking(account);
      } on Object catch (e, st) {
        _handle(e);
        if (_isWorthTelling(e)) onTrouble?.call(e, st, 'syncing');
      }
      // Another device may have turned encryption on or off (off waits for the user).
      await _refreshPending(notify: false);
      final encrypted = GitCryptFilter.mentionsGitCrypt(await _worktreeAttributes());
      if (encrypted != _encrypted && _problem is! SyncEncryptionLost) {
        _encrypted = encrypted;
        await workspace.protectFiles(encrypted);
      }
      await _refreshLocalState();
    } on Object catch (e, st) {
      _problem = SyncFailed(e);
      onTrouble?.call(e, st, 'syncing');
    } finally {
      _setPhase(SyncPhase.idle);
      _schedule();
    }
  }

  Future<GitCredentials?> _credentials() async {
    final id = _settings.accountId;
    if (id == null) return null;
    return await accounts.credentials(id) ?? (throw const SyncAccountMissing());
  }

  /// Returns false when there was something to upload but no token to do it with.
  Future<bool> _exchange() async {
    final credentials = await _credentials();
    for (var attempt = 0; attempt < 3; attempt++) {
      _setPhase(SyncPhase.checking);
      final known = _rewrittenFrom ?? await repository.remoteHead();
      final remote = await repository.fetch(credentials: credentials, progress: _transferring);
      if (!_acceptsRewrittenRemote &&
          known != null &&
          remote != null &&
          known != remote &&
          !await repository.isAncestor(known, remote)) {
        // Fetch moved the tracking branch: remember where we were until the user decides.
        _rewrittenFrom = known;
        throw const _RemoteRewritten();
      }
      _acceptsRewrittenRemote = false;
      _rewrittenFrom = null;
      if (remote != null) await _integrate(remote);
      final head = await repository.head();
      if (head == null || head == remote) return true;
      // Without a token hosts refuse uploads: once refused, keep the commits here.
      if (_settings.accountId == null && _uploadRefusedWithoutToken) return false;
      _setPhase(SyncPhase.uploading);
      try {
        await _upload(credentials);
        return true;
      } on GitAuthFailed {
        if (_settings.accountId != null) rethrow;
        _uploadRefusedWithoutToken = true;
        return false;
      } on GitPushRejectedStale {
        continue; // someone pushed in between: fetch, merge, try again
      } on GitFileTooBig {
        final files = repository;
        if (attempt > 0 || files is! LeavesFilesOut) rethrow;
        final stamp = clock.now().toUtc().toIso8601String().split('.').first.replaceAll(':', '-');
        await (files as LeavesFilesOut).leaveOutTooBig(
            SyncMessages.withoutTooBig(_settings.deviceName), _settings.author,
            backupName: 'before-leaving-out-$stamp');
      }
    }
    throw const GitPushRejectedStale();
  }

  /// Uploads. A cut connection is taken up again at once while each try gets more across, and
  /// twice more when nothing does; then the loop waits ([_handle]).
  Future<void> _upload(GitCredentials? credentials, {bool force = false}) async {
    for (var idle = 0;;) {
      try {
        return await repository.push(credentials: credentials, force: force, progress: _transferring);
      } on GitUploadInterrupted catch (e) {
        idle = e.kept > 0 ? 0 : idle + 1;
        if (idle > 2 || _stopped) rethrow;
        await Future<void>.delayed(Duration(seconds: idle == 0 ? 1 : 2 * idle));
        final path = network.current;
        if (!path.available || (path.expensive && !_settings.syncOnCellular)) rethrow;
      }
    }
  }

  void _transferring(GitProgress progress) {
    if (progress.phase == GitPhase.connecting) return;
    if (progress.phase != GitPhase.uploading) _phase = SyncPhase.downloading;
    _progress = progress;
    _changed();
  }

  /// Merges the remote commit into the folder and the open documents.
  Future<void> _integrate(GitId remote) async {
    final device = _settings.deviceName;
    String? theirs;
    try {
      theirs = (await repository.commitSummary(remote)).device;
    } on GitException {
      theirs = null;
    }
    final theirDevice = theirs ?? unknownDevice;
    final copyName = SyncController._copyName(theirDevice);
    final pending = await repository.prepareMerge(remote,
        merger: merger,
        copyName: copyName,
        author: _settings.author,
        message: SyncMessages.merge(device, theirDevice));
    if (pending == null) return;
    _setPhase(SyncPhase.merging);

    // Links to notes another device renamed: plan the fixes while the index still knows
    // the old names.
    final linkPlans = <(Renamed, List<LinkFix>)>[];
    for (final event in pending.events) {
      if (event is! Renamed || event.on != MergeSide.theirs) continue;
      final from = VaultPath.tryParse(event.from), to = VaultPath.tryParse(event.to);
      if (from == null || to == null) continue;
      final fixes = await workspace.planLinkFixes(from, to);
      if (fixes.isNotEmpty) linkPlans.add((event, fixes));
    }

    // Open documents: merged in memory with whatever was typed since the last save.
    final open = {for (final path in workspace.openPaths()) path.key: path};
    final skip = <String>{};
    final deletedOpen = <VaultPath>[];
    for (final change in pending.changes) {
      final path = open[nfc(change.path)];
      if (path == null) continue;
      final after = change.after;
      if (after == null) {
        deletedOpen.add(path);
        continue;
      }
      final String incoming;
      try {
        incoming = utf8.decode(await repository.blob(after.id));
      } on FormatException {
        continue; // not text: the file merge decides
      }
      final before = change.before;
      final base = before == null ? null : utf8.decode(await repository.blob(before.id), allowMalformed: true);
      final result = await workspace.applyIncoming(path, base: base, incoming: incoming, device: theirDevice);
      if (result == IncomingResult.notOpen) continue;
      skip.add(nfc(change.path));
      final copied = pending.events.any((e) => e is MergeConflict && e.path == change.path);
      if (result == IncomingResult.conflicted && !copied) {
        final copy = copyName(change.path);
        try {
          await vault.writeText(VaultPath(copy), incoming);
          _post((id, date) => ConflictNotice(id, date, path: change.path, copy: copy, device: theirDevice));
        } on Object {
          // The merge kept ours; theirs stays in history.
        }
      }
    }

    final extra = await repository.completeCheckout(pending, skip: skip, merger: merger, copyName: copyName);
    vault.hint();
    for (final path in deletedOpen) {
      if (!await vault.exists(path)) workspace.markDeletedRemotely(path, theirDevice);
    }
    for (final event in [...pending.events, ...extra]) {
      switch (event) {
        case KeptEditedFile(:final path, deletedOn: MergeSide.theirs):
          _post((id, date) => KeptEditedNotice(id, date, path: path, device: theirDevice));
        case KeptEditedFile(:final path):
          _post((id, date) => RestoredFileNotice(id, date, path: path, device: theirDevice));
        case MergeConflict(:final path, :final copyPath):
          _post((id, date) => ConflictNotice(id, date, path: path, copy: copyPath, device: theirDevice));
        case Renamed():
          break;
      }
    }
    for (final (renamed, fixes) in linkPlans) {
      final count = await _applyLinkFixes(fixes);
      if (count > 0) {
        _post((id, date) => LinksUpdatedNotice(id, date, from: renamed.from, to: renamed.to, count: count));
      }
    }
    await _detectLfsPointers(pending.changes);
  }

  /// Applies link edits to files or open documents. Returns how many links changed.
  Future<int> _applyLinkFixes(List<LinkFix> fixes) async {
    final byPath = <VaultPath, List<LinkFix>>{};
    for (final fix in fixes) {
      (byPath[fix.path] ??= []).add(fix);
    }
    var total = 0;
    for (final MapEntry(key: path, value: edits) in byPath.entries) {
      final open = workspace.openText(path);
      String? text = open;
      if (text == null) {
        try {
          text = await vault.readText(path);
        } on VaultException {
          continue;
        }
      }
      final (updated, count) = applyLinkFixes(text, edits);
      if (count == 0) continue;
      if (open != null && await workspace.replaceOpenText(path, updated)) {
        total += count;
        continue;
      }
      try {
        await vault.writeText(path, updated);
        total += count;
      } on VaultException {
        // Left as it was.
      }
    }
    return total;
  }

  Future<void> _detectLfsPointers(List<GitCheckoutChange> changes) async {
    const prefix = 'version https://git-lfs.github.com/spec/v1';
    final pointers = <String>[];
    for (final change in changes) {
      final after = change.after;
      if (after == null) continue;
      try {
        final data = await repository.blob(after.id);
        if (data.length < 400 && latin1.decode(data.take(prefix.length).toList()) == prefix) {
          pointers.add(change.path);
        }
      } on GitException {
        continue;
      }
    }
    if (pointers.isNotEmpty) _post((id, date) => LargeFileStorageNotice(id, date, paths: pointers));
  }

  void _handle(Object error) {
    _failures++;
    final backoff = Duration(seconds: min(30 << min(_failures - 1, 5), 600));
    DateTime pause(Duration wait) => _pausedUntil = clock.now().add(wait);
    switch (error) {
      case SyncAccountMissing():
        _problem = const SyncNoAccount();
      case _RemoteRewritten():
        _problem = const SyncRemoteRewritten();
      case GitAuthFailed():
        _problem = const SyncAuthFailed();
        final account = _settings.accountId;
        if (account != null) accounts.markFailed(account);
      case GitForbidden():
        _problem = const SyncForbidden();
      case GitRepositoryNotFound():
        _problem = const SyncRepositoryNotFound();
      case GitBranchNotFound(:final branch):
        _problem = SyncBranchNotFound(branch);
      case GitOffline():
        _problem = const SyncOffline();
        pause(backoff < _unreachable ? backoff : _unreachable);
      case GitUploadInterrupted(cause: GitOffline()):
        _problem = const SyncOffline();
        pause(backoff);
      case GitUploadInterrupted(:final cause):
        _problem = SyncServerTrouble(cause, pause(backoff), upload: true);
      case GitRateLimited(:final retryAfter):
        final wait = retryAfter ?? backoff;
        _problem = SyncRateLimited(pause(wait < const Duration(seconds: 30) ? const Duration(seconds: 30) : wait));
      case GitNetworkError():
        _problem = SyncServerTrouble(error, pause(backoff < _unreachable ? backoff : _unreachable));
      case GitServerError():
        _problem = SyncServerTrouble(error, pause(backoff));
      case GitPushRejectedStale():
        pause(backoff);
        _problem = null;
      case GitPushRejected(:final reason):
        _problem = SyncPushRefused(reason);
      case GitEncryptionLost(:final path):
        _problem = SyncEncryptionLost(path);
      case GitFilterUnavailable():
        _problem = const SyncEncryptionLocked();
      case GitFilterFailed(:final path):
        _problem = SyncDecryptFailed(path);
      default:
        _problem = SyncFailed(error);
    }
  }
}

/// The longest wait before asking again when nothing answers: asking costs next to nothing, and
/// the connection may be back any moment.
const _unreachable = Duration(minutes: 2);

/// Not being online, or something the panel asks the user for, is no error to write down.
bool _isWorthTelling(Object error) => switch (error) {
      GitUploadInterrupted() => true,
      GitOffline() || GitPushRejectedStale() || GitRateLimited() || GitAuthFailed() => false,
      SyncAccountMissing() || _RemoteRewritten() => false,
      _ => true,
    };

final class _RemoteRewritten implements Exception {
  const _RemoteRewritten();
}

/// Applies the fixes whose text is still as indexed, from the end so earlier ranges stay
/// valid; overlapping ones are skipped. Returns the text and how many were applied.
(String, int) applyLinkFixes(String text, List<LinkFix> fixes) {
  final sorted = [...fixes]..sort((a, b) => b.range.start.compareTo(a.range.start));
  var out = text, count = 0, limit = text.length;
  for (final fix in sorted) {
    final range = fix.range;
    if (range.end > limit) continue;
    final expected = fix.expected;
    if (expected != null && out.substring(range.start, range.end) != expected) continue;
    out = out.replaceRange(range.start, range.end, fix.replacement);
    count++;
    limit = range.start;
  }
  return (out, count);
}
