import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'failure.dart';
import 'installed_app.dart';
import 'native.dart';
import 'package_info.dart';
import 'staging.dart';

/// Puts [staging]'s new version in the place of the app at [folder]. When it throws, the app from before
/// is in its place.
///
/// Linux trades the two folders in one step. Windows has no such step: the app's folder is moved
/// away and the new one moved in, and moved back when that fails; [recover] mends a computer that
/// stopped between the two.
void replaceApp(String folder, Staging staging, {bool? windows}) {
  if (!(windows ?? Platform.isWindows)) return exchangeFolders(folder, staging.app.path);
  Directory(folder).renameSync(staging.old.path);
  try {
    staging.app.renameSync(folder);
  } on FileSystemException {
    staging.old.renameSync(folder);
    rethrow;
  }
}

/// Ends a swap that was cut off between its two moves: the new version goes in, or else the one before
/// goes back. Whether anything was to be mended.
bool recover(String folder, Staging staging) {
  if (Directory(folder).existsSync() || !staging.old.existsSync()) return false;
  try {
    if (PackageInfo.of(staging.app.path) == null) throw const FileSystemException('No new version');
    staging.app.renameSync(folder);
  } on FileSystemException {
    staging.old.renameSync(folder);
  }
  return true;
}

/// The words the app sends its helper: open the new version after the swap, or (the app
/// didn't close after all) only swap.
const restartWord = 'restart', stayWord = 'stay';

/// The helper's work (`bin/note_duo_update.dart`): waits until the app has closed, which is when
/// [fromApp] ends, then swaps. Its own failures go to `failed.txt`; the app from before then opens again.
Future<void> runHelper(
  Staging staging, {
  required Stream<List<int>> fromApp,
  required Future<void> Function(String program, String folder) open,
  Future<void> Function({required bool on})? atNextSignIn,
  Duration settle = const Duration(milliseconds: 400),
  Duration patience = const Duration(seconds: 20),
  bool? windows,
}) async {
  final plan = ReplacePlan.read(staging);
  if (plan == null) return;
  var restart = false;
  try {
    await for (final line in fromApp.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line == restartWord) restart = true;
      if (line == stayWord) restart = false;
    }
  } on Object {
    // A pipe that broke has ended too.
  }
  // The app's last moments: its name on the session's bus, its lock on Windows.
  await Future<void>.delayed(settle);

  final onWindows = windows ?? Platform.isWindows;
  final before = PackageInfo.of(plan.folder);
  final none =
      plan.first &&
      FileSystemEntity.typeSync(plan.folder, followLinks: false) == FileSystemEntityType.notFound;
  String? wrong;
  try {
    final next = PackageInfo.of(staging.app.path);
    if (before == null && !none) throw const UpdateFailure('The app is not in its folder any more.');
    if (next == null || next.build != plan.build) throw const UpdateFailure('The new version is not there.');
    if (before != null) {
      if (next.build.compareTo(before.build) <= 0) throw const UpdateFailure('The new version is older.');
      if (InstalledApp(plan.folder, before).strangers() case [final first, ...]) {
        throw UpdateFailure('There are other files in the app’s folder: $first');
      }
    }
    if (onWindows) await atNextSignIn?.call(on: true);
    final end = DateTime.now().add(patience);
    while (true) {
      try {
        none ? staging.app.renameSync(plan.folder) : replaceApp(plan.folder, staging, windows: onWindows);
        break;
      } on FileSystemException {
        // Windows lets go of a program's files a little after it ended.
        if (!onWindows || DateTime.now().isAfter(end)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  } on UpdateFailure catch (e) {
    wrong = e.message;
  } on FileSystemException catch (e) {
    wrong = '$e';
  }
  // Only once there is an app in its place: until then the next sign-in still has to mend it.
  final there = PackageInfo.of(plan.folder);
  if (onWindows && there != null) await atNextSignIn?.call(on: false);
  if (wrong != null) {
    try {
      staging.failed.writeAsStringSync(wrong, flush: true);
    } on FileSystemException {
      // A full disk: the version is offered again all the same.
    }
  }
  final program = plan.starter ?? (there == null ? null : '${plan.folder}/${there.program}');
  if (restart && program != null) await open(program, plan.folder);
}
