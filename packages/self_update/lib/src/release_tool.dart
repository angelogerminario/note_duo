import 'dart:convert';
import 'dart:io';

import 'download.dart';
import 'failure.dart';
import 'feed.dart';
import 'names.dart';
import 'package_info.dart';
import 'unpack.dart';

// What the release scripts do with a built app (`tool/release.dart`).

/// Writes [folder]'s package.json: its version, and the files it has now.
PackageInfo markPackage(
  String folder, {
  required String version,
  required String build,
  required String target,
  bool packaged = false,
}) {
  final files = {PackageInfo.path};
  for (final entry in Directory(folder).listSync(recursive: true, followLinks: false)) {
    if (entry is Directory) continue;
    final name = entry.path.substring(folder.length + 1).replaceAll(r'\', '/');
    if (entry is Link) throw UpdateFailure('$name is a link: an update can’t have any.');
    if (unsafeName(name) case final why?) throw UpdateFailure('$name has $why.');
    files.add(name);
  }
  final info = PackageInfo.fromJson(
    PackageInfo(version: version, build: build, target: target, files: files, packaged: packaged).toJson(),
  );
  for (final program in [info.program, info.helper]) {
    if (!files.contains(program)) throw UpdateFailure('There is no $program in $folder.');
  }
  File('$folder/${PackageInfo.path}')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('${_pretty(info.toJson())}\n');
  return info;
}

String _pretty(Map<String, Object?> json) => const JsonEncoder.withIndent(' ').convert(json);

/// The feed's text for [archive], to be signed: what it says is read from the archive itself, unpacked in
/// [scratch] with the app's own checks.
Future<String> releaseText(
  File archive, {
  required String notes,
  required Uri url,
  required Directory scratch,
}) async {
  final info = await unpackUpdate(archive, scratch);
  if (info.packaged) throw const UpdateFailure('This folder is for the .deb, not for updates.');
  final release = UpdateRelease(
    target: info.target,
    version: info.version,
    build: info.build,
    notes: notes,
    url: url,
    size: archive.lengthSync(),
    sha256: sha256Of(archive),
  );
  final text = _pretty(release.toJson());
  UpdateRelease.fromJson(jsonDecode(text), local: true);
  return text;
}
