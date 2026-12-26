import 'dart:io';

import 'app_directories.dart';

/// The registry's file in the app's support folder: the home that has it is the one in use.
const _registry = 'vaults.json';

const _id = 'com.angelogerminario.noteduo';

/// The bundle id of earlier versions of the app (internal 1606).
const _idBefore = 'com.angelogerminario.noteduo.flutter';

/// The Mac app's folders without the App Sandbox (internal 1270), the same on every Mac:
/// Application Support (`~/Library/Application Support/<bundle id>`, the built-in vaults in
/// its `Vaults`). Never `~/Documents` itself, as the system would give: the user's own folders
/// are there (their notes among them), and a built-in vault of the same name would take theirs.
///
/// The app was called [_idBefore] before: what is in that home is copied here once, and stays
/// there as it was. When it can't be copied that home is used, and [onError] is told. A test build
/// under an id of its own (internal 1613) starts empty: it never gets the user's vaults.
Future<AppDirectories> settleMacHome({
  required String home,
  required String bundleId,
  required void Function(Object error, StackTrace stack) onError,
}) async {
  final dirs = _homeOf(home, bundleId);
  if (bundleId != _id) return dirs;
  // The registry comes last: with it, all of it is here.
  if (await File('${dirs.support}/$_registry').exists()) return dirs;
  final before = await _outOfContainer(home, onError);
  if (!await File('${before.support}/$_registry').exists()) return dirs;
  // Still in its container (its Documents may be a link to the user's own): used as it is.
  if (before.support != _homeOf(home, _idBefore).support) return before;
  try {
    await _copyHome(before, dirs);
    return dirs;
  } on Object catch (e, stack) {
    onError(e, stack);
    return before;
  }
}

AppDirectories _homeOf(String home, String bundleId) {
  final support = '$home/Library/Application Support/$bundleId';
  return AppDirectories(
    documents: '$support/Vaults',
    support: support,
    caches: '$home/Library/Caches/$bundleId',
  );
}

/// The home of [_idBefore]. Its sandboxed app kept it in the container
/// (`~/Library/Containers/<bundle id>/Data`): what is there is moved out once. When it can't be
/// moved the container is used as it was, and [onError] is told.
Future<AppDirectories> _outOfContainer(
  String home,
  void Function(Object error, StackTrace stack) onError,
) async {
  final dirs = _homeOf(home, _idBefore);
  final data = '$home/Library/Containers/$_idBefore/Data';
  final old = AppDirectories(
    documents: '$data/Documents',
    support: '$data/Library/Application Support/$_idBefore',
    caches: '$data/Library/Caches/$_idBefore',
  );
  // Moved already, or never sandboxed on this Mac.
  if (await File('${dirs.support}/$_registry').exists()) return dirs;
  if (!await File('${old.support}/$_registry').exists()) return dirs;
  try {
    if (await FileSystemEntity.isLink(old.documents)) {
      throw FileSystemException('The container’s Documents is a link: its vaults stay', old.documents);
    }
    await _move([...await _steps(old.documents, dirs.documents), ...await _steps(old.support, dirs.support)]);
    return dirs;
  } on Object catch (e, stack) {
    onError(e, stack);
    return old;
  }
}

/// Copies [from]'s vaults and device state into [to]: first beside it, so a copy cut short is
/// never taken for the home, then into its place. `cp -c` clones on APFS: at once, and no room
/// taken. Not the caches: the indexes are rebuilt.
Future<void> _copyHome(AppDirectories from, AppDirectories to) async {
  final beside = Directory('${to.support}.copying');
  if (await beside.exists()) await beside.delete(recursive: true); // one cut short
  await beside.create(recursive: true);
  try {
    // All that is in it, its vaults too: links stay links, dates and rights stay.
    final done = await Process.run('/bin/cp', ['-cRp', '${from.support}/.', beside.path]);
    if (done.exitCode != 0) throw FileSystemException('Not copied: ${done.stderr}', from.support);
    await _move(await _steps(beside.path, to.support));
  } finally {
    if (await beside.exists()) await beside.delete(recursive: true);
  }
}

/// Goes through [steps], the registry last (so one cut short goes on at the next launch).
/// Renames on one volume: nothing is copied, deleted or written over. A step that fails undoes
/// the ones before it.
Future<void> _move(List<({String from, String to})> steps) async {
  final registry = steps.indexWhere((s) => s.from.endsWith('/$_registry'));
  steps.add(steps.removeAt(registry));

  final done = <({String from, String to})>[];
  try {
    for (final step in steps) {
      await _rename(step.from, step.to);
      done.add(step);
    }
  } on Object {
    for (final step in done.reversed) {
      await _rename(step.to, step.from);
    }
    rethrow;
  }
}

/// Each entry of [from] and its place in [to]. One whose place is taken stays where it is if it
/// is a file (a log, Finder's `.DS_Store`); a folder (a vault) there stops the move.
Future<List<({String from, String to})>> _steps(String from, String to) async {
  if (!await Directory(from).exists()) return const [];
  await Directory(to).create(recursive: true);
  final steps = <({String from, String to})>[];
  await for (final entry in Directory(from).list(followLinks: false)) {
    final target = '$to/${entry.path.split('/').last}';
    if (await FileSystemEntity.type(target, followLinks: false) == FileSystemEntityType.notFound) {
      steps.add((from: entry.path, to: target));
    } else if (entry is! File) {
      throw FileSystemException('A folder of this name is already there', target);
    }
  }
  return steps;
}

Future<void> _rename(String from, String to) async {
  await switch (await FileSystemEntity.type(from, followLinks: false)) {
    FileSystemEntityType.directory => Directory(from).rename(to),
    FileSystemEntityType.link => Link(from).rename(to),
    _ => File(from).rename(to),
  };
}
