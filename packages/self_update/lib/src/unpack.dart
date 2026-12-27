import 'dart:async';
import 'dart:io';

import 'package:tar/tar.dart';

import 'failure.dart';
import 'names.dart';
import 'native.dart';
import 'package_info.dart';

/// More than any version unpacks to: 2 GB in 20,000 files.
const _mostBytes = 2 << 30;
const _mostFiles = 20000;

/// Unpacks [archive] (a .tar.gz of one folder) into [into], a new folder that gets what is inside that
/// one, and gives its package.json back.
///
/// The archive is read twice: every name in it is looked at before the first file is written, and a path
/// out of the folder, a link or anything else that is no file or folder refuses it all.
///
/// It takes a while: off the UI isolate.
Future<PackageInfo> unpackUpdate(File archive, Directory into, {int mostBytes = _mostBytes}) async {
  final files = <String>{}, folded = <String>{};
  String? top;
  await _read(archive, mostBytes, (entry) {
    final name = _nameOf(entry);
    final isFolder = entry.type == TypeFlag.dir;
    if (unsafeName(name) case final why?) {
      throw UpdateFailure('The archive has a ${isFolder ? 'folder' : 'file'} with $why: ${_shown(name)}');
    }
    if (!isFolder && entry.type != TypeFlag.reg && entry.type != TypeFlag.regA) {
      throw UpdateFailure('The archive has a link or a device: ${_shown(name)}');
    }
    top ??= name.split('/').first;
    if (isFolder && name == top) return;
    if (!name.startsWith('$top/')) throw const UpdateFailure('The archive is not one folder.');
    if (isFolder) return;
    final inside = name.substring(top!.length + 1);
    if (!folded.add(inside.toLowerCase())) throw UpdateFailure('The archive has $inside twice.');
    files.add(inside);
    if (files.length > _mostFiles) throw const UpdateFailure('The archive has too many files.');
  });
  if (files.isEmpty) throw const UpdateFailure('The archive is empty.');

  // Never into a folder that is there: something in it could be a link to elsewhere.
  if (FileSystemEntity.typeSync(into.path, followLinks: false) != FileSystemEntityType.notFound) {
    throw const UpdateFailure('The folder to unpack into is there already.');
  }
  into.createSync();
  await _read(archive, mostBytes, (entry) async {
    if (entry.type == TypeFlag.dir) return;
    final name = _nameOf(entry).substring(top!.length + 1);
    // What was looked at, should the file have changed in between.
    if (!files.remove(name)) throw UpdateFailure('The archive changed: ${_shown(name)}');
    final file = File('${into.path}/$name')..parent.createSync(recursive: true);
    file.createSync(exclusive: true);
    final out = file.openSync(mode: FileMode.writeOnly);
    try {
      await for (final piece in entry.contents) {
        out.writeFromSync(piece);
      }
      // On the disk before the folder takes the app's place.
      out.flushSync();
      if (out.lengthSync() != entry.size) throw UpdateFailure('The archive’s $name is cut short.');
    } finally {
      out.closeSync();
    }
    if (entry.header.mode & 0x49 != 0) makeRunnable(file.path);
    folded.remove(name.toLowerCase());
  });
  if (files.isNotEmpty || folded.isNotEmpty) throw const UpdateFailure('The archive changed.');
  return _checked(into);
}

/// The package.json of what was unpacked: it lists every file there is, and the two programs are among them.
PackageInfo _checked(Directory into) {
  final info = PackageInfo.of(into.path);
  if (info == null) throw const UpdateFailure('The archive has no package.json.');
  final there = {
    for (final entry in into.listSync(recursive: true, followLinks: false))
      if (entry is! Directory) entry.path.substring(into.path.length + 1).replaceAll(r'\', '/'),
  };
  if (info.files.length != there.length || !info.files.containsAll(there)) {
    throw const UpdateFailure('The archive’s files are not the ones it lists.');
  }
  for (final program in [info.program, info.helper]) {
    if (!there.contains(program)) throw UpdateFailure('The archive has no $program.');
  }
  return info;
}

/// Hands each entry of [archive] to [take], in order.
Future<void> _read(File archive, int mostBytes, FutureOr<void> Function(TarEntry entry) take) async {
  var unpacked = 0;
  final reader = TarReader(
    archive.openRead().transform(gzip.decoder).map((piece) {
      unpacked += piece.length;
      if (unpacked > mostBytes) throw const UpdateFailure('The archive unpacks to too much.');
      return piece;
    }),
  );
  try {
    while (await reader.moveNext()) {
      await take(reader.current);
    }
  } on UpdateFailure {
    rethrow;
  } on FileSystemException {
    rethrow;
  } on Object catch (e) {
    // Broken archives end in errors of several kinds.
    throw UpdateFailure('The archive can’t be read ($e).');
  } finally {
    await reader.cancel();
  }
}

/// A folder's name comes with a slash at its end.
String _nameOf(TarEntry entry) {
  final name = entry.name;
  return entry.type == TypeFlag.dir && name.endsWith('/') ? name.substring(0, name.length - 1) : name;
}

String _shown(String name) =>
    Uri.encodeFull(name.length > 80 ? '${name.substring(0, 80)}…' : name).replaceAll('%20', ' ');
