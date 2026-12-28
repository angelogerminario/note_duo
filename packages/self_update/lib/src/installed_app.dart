import 'dart:io';

import 'native.dart';
import 'package_info.dart';

/// The app as it is on this computer: the folder of its program, packed by the release scripts.
final class InstalledApp {
  const InstalledApp(this.folder, this.info, {String? place, this.starter}) : _place = place;

  /// The one whose program is at [executable]; null for a build nobody packed.
  static InstalledApp? of(String executable, {Map<String, String>? environment}) {
    final folder = File(executable).parent.path;
    final info = PackageInfo.of(folder);
    if (info == null) return null;
    final env = environment ?? Platform.environment;
    final users = info.windows ? null : userPlace(env);
    // The start script's name is passed on to every program this one starts: only its own two take it.
    final started = info.packaged || folder == users;
    return InstalledApp(folder, info, place: users, starter: started ? env[starterName] : null);
  }

  /// An app its system installs from a file, as Android does: a newer version is found, and fetched and
  /// opened by hand.
  factory InstalledApp.byHand({required String version, required String build, required String target}) =>
      InstalledApp(
        '/note-duo',
        PackageInfo(version: version, build: build, target: target, files: {}, packaged: true),
      );

  /// Where the newer versions of a package's app go, a folder of the user's; null without a home. The
  /// .deb's start script (app/linux/runner/start.sh) looks there too.
  static String? userPlace(Map<String, String> environment) {
    final data = environment['XDG_DATA_HOME'] ?? '', home = environment['HOME'] ?? '';
    // One that isn't absolute doesn't count, says the XDG specification.
    if (data.startsWith('/')) return '$data/note-duo-app/note-duo';
    return home.startsWith('/') ? '$home/.local/share/note-duo-app/note-duo' : null;
  }

  /// What the start script calls itself in the environment.
  static const starterName = 'NOTE_DUO_START';

  final String folder;
  final PackageInfo info;
  final String? _place;

  /// The program that opens the newest version there is; null where that is the app's own program.
  final String? starter;

  /// The folder a newer version goes into: the app's own, or the user's for a package's app. That one may
  /// not be there yet.
  String get place => info.packaged ? _place ?? folder : folder;

  /// The build in [place]; null when there is none.
  String? get placedBuild => PackageInfo.of(place)?.build;

  /// Files a file manager leaves in any folder, and WebView2's own beside the program where the app
  /// couldn't give it another place.
  static final _left = RegExp(
    r'^(.*/)?(\.directory|\.DS_Store|desktop\.ini|Thumbs\.db)$|^note_duo\.exe\.WebView2/',
    caseSensitive: false,
  );

  /// What is in the folder and isn't the app's: someone's own files, which replacing the folder would
  /// take along. By their paths in it.
  List<String> strangers() {
    final others = <String>[];
    for (final entry in Directory(folder).listSync(recursive: true, followLinks: false)) {
      final name = entry.path.substring(folder.length + 1).replaceAll(r'\', '/');
      if (entry is Directory) {
        // An empty one is still somebody's; one of ours has files.
        final ours = info.files.any((file) => file.startsWith('$name/'));
        if (!ours && !_left.hasMatch('$name/')) others.add('$name/');
      } else if (!info.files.contains(name) && !_left.hasMatch(name)) {
        others.add(name);
      }
    }
    return others;
  }

  /// Whether the app can put another version in its [place]: not where this user can't write, not with
  /// somebody's files inside, and only on a disk that can do it in one step. Tried with two empty
  /// folders beside it.
  bool replaceable() {
    // A package's app in a home nobody knows.
    if (info.packaged && place == folder) return false;
    final tries = <Directory>[];
    try {
      final parent = Directory(place).parent;
      final there = FileSystemEntity.typeSync(place, followLinks: false);
      if (info.packaged && there == FileSystemEntityType.notFound) {
        parent.createSync(recursive: true);
      } else {
        final app = info.packaged ? PackageInfo.of(place) : info;
        if (app == null || InstalledApp(place, app).strangers().isNotEmpty) return false;
        Directory(place).createTempSync('.note-duo-').deleteSync();
      }
      tries.add(parent.createTempSync('.note-duo-'));
      if (Platform.isWindows) return true;
      tries.add(parent.createTempSync('.note-duo-'));
      exchangeFolders(tries.first.path, tries.last.path);
      return true;
    } on FileSystemException {
      return false;
    } finally {
      for (final folder in tries) {
        try {
          folder.deleteSync();
        } on FileSystemException {
          // Empty and out of the way.
        }
      }
    }
  }

  /// Takes the app's files out of its folder, and the folders that are empty then: whatever else is in
  /// there is somebody's and stays. For Windows' setup, which runs it from elsewhere.
  void remove() {
    for (final name in info.files) {
      final file = File('$folder/$name');
      if (file.existsSync()) file.deleteSync();
    }
    // The deepest first.
    final folders = [
      for (final entry in Directory(folder).listSync(recursive: true, followLinks: false))
        if (entry is Directory) entry,
    ]..sort((a, b) => b.path.length.compareTo(a.path.length));
    for (final folder in [...folders, Directory(this.folder)]) {
      if (folder.listSync(followLinks: false).isEmpty) folder.deleteSync();
    }
  }
}
