import 'dart:convert';
import 'dart:io';

import 'failure.dart';
import 'feed.dart';
import 'names.dart';

/// What the release scripts write into a packed app (`data/package.json`): which build it is, and its
/// files. A folder without it (a build just made) doesn't update itself.
final class PackageInfo {
  const PackageInfo({
    required this.version,
    required this.build,
    required this.target,
    required this.files,
    this.packaged = false,
  });

  factory PackageInfo.fromJson(Object? json) {
    if (json
        case {
          'version': final String version,
          'build': final String build,
          'target': final String target,
          'files': final List<Object?> files,
        }
        when UpdateRelease.isVersion(version) &&
            UpdateRelease.isBuild(build) &&
            UpdateRelease.isTarget(target)) {
      final names = [...files.whereType<String>()];
      if (names.length == files.length && names.every((name) => unsafeName(name) == null)) {
        return PackageInfo(
          version: version,
          build: build,
          target: target,
          files: names.toSet(),
          packaged: json['packaged'] == true,
        );
      }
    }
    throw const UpdateFailure('The app’s package.json can’t be read.');
  }

  /// The one in [folder]; null when there is none that can be read.
  static PackageInfo? of(String folder) {
    try {
      return PackageInfo.fromJson(jsonDecode(File('$folder/$path').readAsStringSync()));
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on UpdateFailure {
      return null;
    }
  }

  static const path = 'data/package.json';

  final String version, build, target;

  /// Every file of the app, this one too, by its path in the folder.
  final Set<String> files;

  /// The system's package put it there (a .deb), in a folder that is the system's: newer versions go into the
  /// user's own (`InstalledApp.place`), and the package's start script opens the newest.
  final bool packaged;

  bool get windows => target.startsWith('windows-');

  /// The app's program, and the one that replaces the folder.
  String get program => windows ? 'note_duo.exe' : 'note_duo';
  String get helper => windows ? 'note_duo_update.exe' : 'note_duo_update';

  Map<String, Object?> toJson() => {
    'version': version,
    'build': build,
    'target': target,
    if (packaged) 'packaged': true,
    'files': [...files]..sort(),
  };
}
