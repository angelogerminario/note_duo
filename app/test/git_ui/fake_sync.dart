import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord;
import 'package:note_duo/platform/background_task.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

// A git vault's sync for widget tests (the UI's view of `SyncController`).

Finder key(String k) => find.byKey(Key(k));

const settings = GitVaultSettings(
  remoteUrl: 'https://github.com/octo/notes.git',
  branch: 'main',
  authorName: 'Octo',
  authorEmail: '',
  deviceName: 'iPhone',
);

SyncState state({
  SyncPhase phase = SyncPhase.idle,
  GitProgress? progress,
  SyncProblem? problem,
  DateTime? lastSync,
  int unpushed = 0,
  List<GitChange> pending = const [],
  List<SyncNotice> notices = const [],
  List<ConflictItem> conflicts = const [],
  List<CommitSummary> commits = const [],
  GitVaultSettings settings = settings,
  bool encrypted = false,
}) => SyncState(
  settings: settings,
  phase: phase,
  progress: progress,
  problem: problem,
  lastSync: lastSync,
  unpushedCount: unpushed,
  pendingChanges: pending,
  notices: notices,
  conflicts: conflicts,
  recentCommits: commits,
  isEncrypted: encrypted,
);

/// A git vault's sync, as the panel sees it; records what it was asked.
base class FakeSync implements VaultSync {
  FakeSync(this._state);

  SyncState _state;
  final _states = StreamController<SyncState>.broadcast();
  final calls = <String>[];

  set state(SyncState s) {
    _state = s;
    _states.add(s);
  }

  @override
  SyncState get state => _state;
  @override
  Stream<SyncState> get states => _states.stream;
  @override
  Future<void> syncNow() async => calls.add('syncNow');
  @override
  void dismissNotice(int id) => calls.add('dismiss $id');
  @override
  void dismissAllNotices() => calls.add('dismissAll');
  @override
  Future<void> mergeRewrittenRemote() async => calls.add('merge');
  @override
  Future<void> resetToRemote() async => calls.add('reset');
  @override
  Future<void> keepEncryption() async => calls.add('keep encryption');
  @override
  Future<void> allowUnencrypted() async => calls.add('allow unencrypted');

  /// Every settings change, applied to the state.
  final settingsLog = <GitVaultSettings>[];

  @override
  Future<void> updateSettings(GitVaultSettings next) async {
    calls.add('settings cellular=${next.syncOnCellular}');
    settingsLog.add(next);
    final s = _state;
    state = SyncState(
      settings: next,
      phase: s.phase,
      problem: s.problem,
      tooBig: s.tooBig,
      lastSync: s.lastSync,
      unpushedCount: s.unpushedCount,
      pendingChanges: s.pendingChanges,
      notices: s.notices,
      conflicts: s.conflicts,
      recentCommits: s.recentCommits,
      isEncrypted: s.isEncrypted,
    );
  }

  /// Files' texts for the resolver; what it resolved.
  final texts = <String, String>{};
  final resolved = <String?>[];

  @override
  Future<String?> textAt(String path) async => texts[path];
  @override
  Future<void> resolve(ConflictItem conflict, {String? text}) async {
    calls.add('resolve ${conflict.notePath}');
    resolved.add(text);
  }

  @override
  Future<void> resolveTakingCopy(ConflictItem conflict) async => calls.add('take ${conflict.copyPath}');

  /// A file's versions and their texts (by blob id); what was restored.
  final history = <String, List<FileVersion>>{};
  final blobs = <GitId, String>{};
  bool shallow = false;

  @override
  Future<List<FileVersion>> versions(String path) async => history[path] ?? const [];
  @override
  Future<Uint8List> content(FileVersion version) async => utf8.encode(blobs[version.blob] ?? '');
  @override
  Future<void> restoreVersion(FileVersion version, String path) async =>
      calls.add('restore $path ${version.blob}');

  /// Deleted files and where a restore puts each (its path by default).
  final deleted = <DeletedFile>[];
  final restoredAt = <String, String>{};

  @override
  Future<List<DeletedFile>> deletedFiles() async => deleted;
  @override
  Future<String> restoreDeleted(DeletedFile file) async {
    calls.add('undelete ${file.path}');
    return restoredAt[file.path] ?? file.path;
  }

  /// The vault's key on this device; the keys that open it (by fingerprint).
  VaultKeyRecord? key;
  final opensWith = <String>{};

  @override
  Future<VaultKeyRecord?> encryptionKey() async => key;
  @override
  Future<void> unlock(VaultKeyRecord record) async {
    if (!opensWith.contains(record.fingerprint)) throw const WrongVaultKey();
    calls.add('unlock');
    key = record;
    state = _with(state, unlocked: true);
  }

  /// Holds turning encryption on, as a long upload does.
  Completer<void>? encryptGate;

  @override
  Future<void> turnOnEncryption(VaultKeyRecord record, {required EncryptionHistory history}) async {
    calls.add('encrypt ${history.name}');
    await encryptGate?.future;
    key = record;
    state = _with(state, encrypted: true);
  }

  @override
  Future<void> turnOffEncryption() async {
    calls.add('decrypt');
    state = _with(state, encrypted: false);
  }

  /// Whether the attributes encrypt PDFs (an older encrypted vault's).
  bool pdfsEncrypted = false;

  @override
  Future<bool> encryptsPdfs() async => pdfsEncrypted;

  @override
  Future<void> stopEncryptingPdfs() async {
    calls.add('pdfs plain');
    pdfsEncrypted = false;
  }

  @override
  Future<bool> isShallow() async => shallow;
  @override
  void setActive(bool active) => calls.add('active $active');
  @override
  Future<void> syncBeforeBackground() async => calls.add('push');
}

final class RecordingTasks implements BackgroundTasks {
  final names = <String>[];
  bool readable = true;
  @override
  Future<bool> canReadFiles() async => readable;
  @override
  Future<void> run(String name, Future<void> Function() work) {
    names.add(name);
    return work();
  }
}

/// [s] encrypted or not, or without its locked problem once [unlocked].
SyncState _with(SyncState s, {bool? encrypted, bool unlocked = false}) => SyncState(
  settings: s.settings,
  problem: unlocked && s.problem is SyncEncryptionLocked ? null : s.problem,
  lastSync: s.lastSync,
  unpushedCount: s.unpushedCount,
  pendingChanges: s.pendingChanges,
  notices: s.notices,
  conflicts: s.conflicts,
  recentCommits: s.recentCommits,
  isShallow: s.isShallow,
  isEncrypted: encrypted ?? s.isEncrypted,
);
