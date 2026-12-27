import 'dart:convert';
import 'dart:io';

import 'installed_app.dart';

/// The folder beside the app's ([InstalledApp.place]) where a new version is made ready: on the same disk, so it takes the
/// app's place by a rename.
///
/// - `download`: the archive, until it is unpacked.
/// - `app`: the new version; after the swap on Linux, the one before.
/// - `old`: the version before, on Windows.
/// - `plan.json` and the helper's own copy, which does the swap (`bin/note_duo_update.dart`).
/// - `failed.txt`: why it didn't work, for the app's next start.
final class Staging {
  const Staging(this.path);

  factory Staging.beside(InstalledApp app) {
    final folder = Directory(app.place);
    final name = folder.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
    // A dot hides it on Linux.
    return Staging('${folder.parent.path}/${app.info.windows ? '' : '.'}$name.update');
  }

  final String path;

  File get download => File('$path/download');
  Directory get app => Directory('$path/app');
  Directory get old => Directory('$path/old');
  File get plan => File('$path/plan.json');
  File get failed => File('$path/failed.txt');

  /// Empty and there. Throws when what is left of the last one can't go.
  void renew() {
    clear();
    Directory(path).createSync();
  }

  /// Away with it, out of the way in one step first: a helper still at work then finds nothing to put
  /// in the app's place, never half of it.
  void clear() {
    final parent = Directory(path).parent;
    final name = _nameOf(path);
    if (FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound) {
      final gone = '$path.gone-${DateTime.now().microsecondsSinceEpoch}';
      if (FileSystemEntity.isLinkSync(path)) {
        Link(path).deleteSync();
      } else if (FileSystemEntity.isFileSync(path)) {
        File(path).deleteSync();
      } else {
        Directory(path).renameSync(gone);
      }
    }
    for (final entry in parent.listSync(followLinks: false)) {
      if (entry is Directory && _nameOf(entry.path).startsWith('$name.gone-')) {
        entry.deleteSync(recursive: true);
      }
    }
  }

  /// Why the last swap didn't work; null when it did, or there was none.
  String? failure() {
    try {
      return failed.readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}

String _nameOf(String path) => path.split(RegExp(r'[/\\]')).lastWhere((part) => part.isNotEmpty);

/// What the helper is to do: put `app` in the place of [folder] and start it there again.
final class ReplacePlan {
  const ReplacePlan({required this.folder, required this.build, this.first = false, this.starter});

  static ReplacePlan? read(Staging staging) {
    try {
      final Object? json = jsonDecode(staging.plan.readAsStringSync());
      if (json case {'folder': final String folder, 'build': final String build}) {
        return ReplacePlan(
          folder: folder,
          build: build,
          first: json['first'] == true,
          starter: json['starter'] is String ? json['starter'] as String : null,
        );
      }
    } on FileSystemException {
      // None.
    } on FormatException {
      // Cut short.
    }
    return null;
  }

  final String folder;

  /// The new version's build.
  final String build;

  /// There may be no [folder] yet: a package's app gets its first version in the user's own.
  final bool first;

  /// What to open instead of the app's own program ([InstalledApp.starter]).
  final String? starter;

  void write(Staging staging) => staging.plan.writeAsStringSync(
    jsonEncode({'folder': folder, 'build': build, 'first': first, 'starter': ?starter}),
    flush: true,
  );
}
