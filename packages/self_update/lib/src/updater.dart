import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'download.dart';
import 'failure.dart';
import 'feed.dart';
import 'installed_app.dart';
import 'package_info.dart';
import 'replacing.dart';
import 'staging.dart';
import 'unpack.dart';

enum UpdaterStage { checking, current, found, loading, preparing, ready, failed }

/// What the updater is at.
final class UpdaterReport {
  const UpdaterReport(
    this.stage, {
    this.release,
    this.received = 0,
    this.checked,
    this.byHand = false,
    this.error = '',
    this.offline = false,
  });

  final UpdaterStage stage;
  final UpdateRelease? release;
  final int received;
  final DateTime? checked;

  /// The app can't replace itself where it is: the version is fetched and installed by hand.
  final bool byHand;
  final String error;
  final bool offline;
}

/// Looks for a newer version, downloads it, checks it and leaves it to the helper to put in the app's
/// place (`runHelper`).
final class SelfUpdater {
  SelfUpdater({
    required this.app,
    required this.feed,
    required this.publicKey,
    required this.memory,
    this.local = false,
    this.tick = const Duration(hours: 1),
    this.soon = const Duration(seconds: 5),
  });

  final InstalledApp app;
  final Uri feed;

  /// Ed25519, base64.
  final String publicKey;

  /// Where the time of the last look is kept.
  final File memory;

  /// Being tried, from this computer.
  final bool local;

  /// How often it asks itself whether a day has gone by, and how long after the start first.
  final Duration tick, soon;

  final _reports = StreamController<UpdaterReport>.broadcast();
  Stream<UpdaterReport> get reports => _reports.stream;

  Timer? _soon, _ticking;
  bool _automatic = false, _busy = false, _closed = false;
  UpdateRelease? _found;
  bool _byHand = false;
  Downloader? _loading;
  bool _cancelled = false;
  Process? _helper;
  DateTime? _checked;

  /// What the last swap left is cleared, and its failure told; then a look a day while [automatic].
  void start({required bool automatic}) {
    if (_soon != null || _closed) return;
    _automatic = automatic;
    _checked = _readChecked();
    final failure = Staging.beside(app).failure();
    if (failure != null) scheduleMicrotask(() => _tell(UpdaterStage.failed, error: failure));
    // Later: the helper that just started this app has to end first (Windows keeps a running
    // program's folder).
    _soon = Timer(soon, _regularly);
    _ticking = Timer.periodic(tick, (_) => _regularly());
  }

  // ignore: use_setters_to_change_properties
  void setAutomatic(bool automatic) => _automatic = automatic;

  /// The program that waits for the app's end once a version is ready, for a test to end it.
  int? get helperPid => _helper?.pid;

  void close() {
    _closed = true;
    _soon?.cancel();
    _ticking?.cancel();
    _loading?.cancel();
    unawaited(_reports.close());
  }

  void _regularly() {
    if (_busy || _helper != null) return;
    _tidy();
    if (!_automatic) return;
    final last = _checked, now = DateTime.now();
    if (last != null && !last.isAfter(now) && now.difference(last) < const Duration(days: 1)) return;
    unawaited(check(asked: false));
  }

  void _tidy() {
    try {
      final staging = Staging.beside(app);
      if (!Directory(staging.path).parent.existsSync() || !app.replaceable()) return;
      staging.clear();
    } on FileSystemException {
      // Still in use: the next time.
    }
  }

  void _tell(UpdaterStage stage, {int received = 0, String error = '', bool offline = false}) {
    if (_closed) return;
    _reports.add(
      UpdaterReport(
        stage,
        release: stage == UpdaterStage.current ? null : _found,
        received: received,
        checked: _checked,
        byHand: _byHand,
        error: error,
        offline: offline,
      ),
    );
  }

  /// Looks now. One nobody [asked] for says nothing when it fails.
  Future<void> check({bool asked = true}) async {
    if (_busy || _helper != null || _closed) return;
    _busy = true;
    try {
      await _look(asked: asked);
      _tell(_found == null ? UpdaterStage.current : UpdaterStage.found);
    } on UpdateFailure catch (e) {
      if (asked) _tell(UpdaterStage.failed, error: e.message, offline: e.offline);
    } finally {
      _busy = false;
    }
  }

  Future<void> _look({required bool asked}) async {
    if (asked) {
      _found = null;
      _tell(UpdaterStage.checking);
    }
    final UpdateRelease release;
    try {
      release = await readFeed(
        await Downloader(local: local).feed(feed),
        publicKey: publicKey,
        target: app.info.target,
        local: local,
      );
    } on UpdateFailure catch (e) {
      // A server that answers nonsense isn't asked again before tomorrow.
      if (!asked && !e.offline) _remember();
      rethrow;
    }
    _remember();
    // Never an older one, whatever is signed.
    final newer = release.build.compareTo(app.info.build) > 0;
    // A package's app that runs although the user's folder has this version: it can't start here, for want
    // of a library. The newest package brings that.
    final tried = app.info.packaged && (app.placedBuild ?? '').compareTo(release.build) >= 0;
    _byHand = newer && (tried || !app.replaceable());
    _found = newer ? release : null;
  }

  /// Downloads what was found (looking first when there is nothing yet) and makes it ready.
  Future<void> install() async {
    if (_busy || _helper != null || _closed) return;
    _busy = true;
    _cancelled = false;
    final staging = Staging.beside(app);
    try {
      if (_found == null) {
        await _look(asked: true);
        if (_found == null) return _tell(UpdaterStage.current);
      }
      final release = _found!;
      if (_byHand) return _tell(UpdaterStage.found);
      if (_cancelled) throw const DownloadCancelled();
      final loading = _loading = Downloader(local: local);
      _tell(UpdaterStage.loading);
      staging.renew();
      var told = 0;
      await loading.archive(
        release,
        staging.download,
        onReceived: (received) {
          // Once per percent: a fast line gives thousands of pieces.
          final percent = received * 100 ~/ release.size;
          if (percent == told) return;
          told = percent;
          _tell(UpdaterStage.loading, received: received);
        },
      );
      _loading = null;
      _tell(UpdaterStage.preparing);
      await _prepareApart(staging.path, release, app.info.build);
      if (_closed) return;
      _helper = await _startHelper(staging, release);
      _helper!.stdin.done.ignore(); // a broken pipe is heard of in [_say]
      _tell(UpdaterStage.ready);
    } on DownloadCancelled {
      _clear(staging);
      _tell(UpdaterStage.found);
    } on UpdateFailure catch (e) {
      _clear(staging);
      _tell(UpdaterStage.failed, error: e.message, offline: e.offline);
    } on FileSystemException catch (e) {
      // A full disk, for one.
      _clear(staging);
      _tell(UpdaterStage.failed, error: '$e');
    } on ProcessException catch (e) {
      _clear(staging);
      _tell(UpdaterStage.failed, error: '$e');
    } finally {
      _loading = null;
      _busy = false;
    }
  }

  void _clear(Staging staging) {
    try {
      staging.clear();
    } on FileSystemException {
      // At the next start.
    }
  }

  Future<Process> _startHelper(Staging staging, UpdateRelease release) async {
    ReplacePlan(
      folder: app.place,
      build: release.build,
      first: app.info.packaged,
      // The package's app is there in any case.
      starter: app.starter ?? (app.info.packaged ? '${app.folder}/${app.info.program}' : null),
    ).write(staging);
    // This version's own, which was tried with it; a copy, as Windows can't move a running program's folder.
    final helper = File('${app.folder}/${app.info.helper}').copySync('${staging.path}/${app.info.helper}');
    return Process.start(
      helper.path,
      const [],
      workingDirectory: staging.path,
      // It outlives the app; its input ends when the app does, however that ends.
      mode: ProcessStartMode.detachedWithStdio,
    );
  }

  void cancel() {
    _cancelled = true;
    _loading?.cancel();
  }

  /// The app is about to quit: it is to open again as the new version. False when nothing is ready.
  Future<bool> restart() => _say(restartWord);

  /// It didn't quit after all: the new version goes in when it does.
  Future<bool> stay() => _say(stayWord);

  Future<bool> _say(String word) async {
    final helper = _helper;
    if (helper == null) return false;
    try {
      helper.stdin.writeln(word);
      await helper.stdin.flush();
      return true;
    } on IOException {
      // Somebody ended it: what is ready is thrown away, and can be downloaded again.
      _helper = null;
      _clear(Staging.beside(app));
      _tell(UpdaterStage.failed, error: 'The program that installs the update has ended.');
      return false;
    }
  }

  DateTime? _readChecked() {
    try {
      if (jsonDecode(memory.readAsStringSync()) case {'checked': final int time}) {
        return DateTime.fromMillisecondsSinceEpoch(time);
      }
    } on FileSystemException {
      // Never looked.
    } on FormatException {
      // As good as never.
    }
    return null;
  }

  void _remember() {
    final now = _checked = DateTime.now();
    try {
      memory.writeAsStringSync(jsonEncode({'checked': now.millisecondsSinceEpoch}));
    } on FileSystemException {
      // It looks again after the next start.
    }
  }
}

/// [prepareUpdate] off the caller's isolate; a function of its own, so nothing else is sent along.
Future<void> _prepareApart(String staging, UpdateRelease release, String own) =>
    Isolate.run(() => prepareUpdate(Staging(staging), release, own: own));

/// Checks [staging]'s download against [release] and unpacks it, in this order: nothing of an archive is
/// read before its size and SHA-256 are the signed ones. [own]: this app's build.
Future<void> prepareUpdate(Staging staging, UpdateRelease release, {required String own}) async {
  if (staging.download.lengthSync() != release.size || sha256Of(staging.download) != release.sha256) {
    throw const UpdateFailure('The download is not the one that was signed.');
  }
  final PackageInfo info = await unpackUpdate(staging.download, staging.app);
  if (info.target != release.target || info.build != release.build || info.version != release.version) {
    throw const UpdateFailure('The archive holds another version than its feed says.');
  }
  if (info.packaged || info.build.compareTo(own) <= 0) {
    throw const UpdateFailure('The archive holds no newer version.');
  }
  staging.download.deleteSync();
}
