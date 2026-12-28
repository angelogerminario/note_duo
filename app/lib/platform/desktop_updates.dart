import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:self_update/self_update.dart';

import 'app_updates.dart';
import 'file_views.dart';

/// Where the releases are, with a feed for each system (`scripts/release.sh`).
const _releases = 'https://github.com/angelogerminario/note_duo/releases/latest';

/// The key every update is signed with, the same as the Mac's (SUPublicEDKey in its Info.plist).
const updateKey = 'UcANySIFu7rhYIV27WJvHD6VXQ6mPuX6dGE38UmQk+A=';

/// An update being tried: a feed on this computer (`http://localhost:…/update-<system>.json`) and the key it
/// is signed with. Empty in every build for others.
const _testFeed = String.fromEnvironment('UPDATE_FEED'), _testKey = String.fromEnvironment('UPDATE_KEY');

/// Set by scripts/build-app.sh for an Android app signed with the app's own key, to download from the releases:
/// Google Play updates its own, and one signed with another key takes no update from there.
const androidUpdates = bool.fromEnvironment('ANDROID_UPDATES');

/// This build's, on Android; Windows' and Linux' are in their package.json.
const _version = String.fromEnvironment('APP_VERSION'), _build = String.fromEnvironment('BUILD_STAMP');

/// The Windows and Linux app updates itself (`package:self_update`, internal 2000). Where it can't put a
/// new version in its place (a .deb's folder is the system's), [install] opens the download page. Android's
/// says there is a newer one and opens its download in the browser; the phone installs it.
final class DesktopAppUpdates implements AppUpdates {
  DesktopAppUpdates({
    required Future<void> Function() closeWindow,
    Future<SelfUpdater?> Function()? updater,
    Future<bool> Function(Uri page) openPage = openLink,
    Duration patience = const Duration(seconds: 10),
  }) : _closeWindow = closeWindow,
       _open = updater ?? _own,
       _openPage = openPage,
       _patience = patience;

  /// Closes as the user would: the notes are written first.
  final Future<void> Function() _closeWindow;
  final Future<SelfUpdater?> Function() _open;
  final Future<bool> Function(Uri page) _openPage;

  /// How long closing may take before the app is taken to stay open.
  final Duration _patience;

  final _reports = StreamController<UpdateReport>.broadcast();
  SelfUpdater? _updater;
  UpdaterReport? _last;
  Timer? _staying;
  bool _disposed = false;

  static Future<SelfUpdater?> _own() async {
    final app = Platform.isAndroid
        ? InstalledApp.byHand(version: _version, build: _build, target: 'android-arm64')
        : InstalledApp.of(Platform.resolvedExecutable);
    if (app == null) return null; // a build nobody packed
    final support = await getApplicationSupportDirectory();
    final file = 'update-${app.info.target}.json';
    return SelfUpdater(
      app: app,
      feed: Uri.parse(_testFeed.isEmpty ? '$_releases/download/$file' : _testFeed),
      publicKey: _testFeed.isEmpty ? updateKey : _testKey,
      memory: File('${support.path}/updates.json'),
      local: _testFeed.isNotEmpty,
    );
  }

  @override
  Future<bool> start({required bool automatic}) async {
    if (_updater != null) return true;
    final updater = await _open();
    if (updater == null || _disposed) return false;
    _updater = updater;
    updater.reports.listen((report) {
      _last = report;
      if (!_disposed) _reports.add(_told(report));
    });
    updater.start(automatic: automatic);
    return true;
  }

  static UpdateReport _told(UpdaterReport report) {
    final release = report.release;
    return UpdateReport(
      UpdateStage.values.byName(report.stage.name),
      version: release?.version ?? '',
      build: release?.build ?? '',
      notes: release?.notes ?? '',
      size: release?.size ?? 0,
      received: report.received,
      checked: report.checked,
      byHand: report.byHand,
      error: report.error,
      offline: report.offline,
    );
  }

  @override
  Future<void> setAutomatic(bool automatic) async => _updater?.setAutomatic(automatic);

  @override
  Future<void> check() async => _updater?.check();

  @override
  Future<void> install() async {
    if (_last case UpdaterReport(stage: UpdaterStage.found, byHand: true, :final release?)) {
      final apk = release.target.startsWith('android-');
      await _openPage(apk ? release.url : Uri.parse(_releases));
      return;
    }
    await _updater?.install();
  }

  @override
  Future<void> cancel() async => _updater?.cancel();

  @override
  Future<void> restart() async {
    final updater = _updater;
    if (updater == null || !await updater.restart()) return;
    // Something kept the window open: closed later, the app is not to open again by itself.
    _staying?.cancel();
    _staying = Timer(_patience, () => unawaited(updater.stay()));
    await _closeWindow();
  }

  @override
  Stream<UpdateReport> get reports => _reports.stream;

  void dispose() {
    _disposed = true;
    _staying?.cancel();
    _updater?.close();
    unawaited(_reports.close());
  }
}
