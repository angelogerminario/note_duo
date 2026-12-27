import 'dart:io';
import 'dart:typed_data';

import 'package:vault/vault.dart' show OutsideFile;

import 'pasteboard.dart';

export 'external_drop_host.dart';

// Drops from other apps (Files, Photos, Safari, Finder), which Flutter doesn't receive: a native
// drop view (ios/Runner/ExternalDrop.swift, macos/Runner/WindowDrops.swift, linux/ and
// windows/runner/drop_target) sends them on `noteduo/drop`:
// - `over` {x, y, files?, folders?, text?}: a drag is there, with how many files and folders it
//   carries and whether it is text, where the system says so. The answer (a bool) is whether a
//   drop there would be taken: the pointer shows it.
// - `exit`: it left, or ended.
// - `drop` {x, y, files: [{bytes | path, extension, image, name?, temporary?}], paths, text?}. With
//   an `id` it has `over`'s counts: its files are still on their way and come in `content` {id,
//   files, paths?, text?, failed?}, `failed` the names of those that didn't.
// `ExternalDropHost` hands each to the region under its point.

/// What a drag from another app carries, as far as the system says before the drop; a count it
/// doesn't give is null.
final class ExternalDrag {
  const ExternalDrag({this.files, this.folders, this.isText = false});

  factory ExternalDrag.fromChannel(Map<Object?, Object?> m) => ExternalDrag(
    files: (m['files'] as num?)?.toInt(),
    folders: (m['folders'] as num?)?.toInt(),
    isText: m['text'] == true,
  );

  final int? files;
  final int? folders;

  /// Only text, or a link.
  final bool isText;

  bool get onlyFolders => (folders ?? 0) > 0 && files == 0;
}

/// A drop from another app. Its content may still be on its way (a photo from iCloud).
final class ExternalDrop {
  ExternalDrop(this.drag, this.content);

  final ExternalDrag drag;
  final Future<DropContent> content;
}

/// What was dropped: files, folders (on a computer), else text.
final class DropContent {
  const DropContent({
    this.files = const [],
    this.folders = const [],
    this.paths = const [],
    this.text,
    this.failed = const [],
  });

  factory DropContent.fromChannel(Map<Object?, Object?> m) {
    List<T> list<T>(String key) => [for (final v in m[key] as List<Object?>? ?? const []) v! as T];
    final files = [for (final f in list<Map<Object?, Object?>>('files')) DroppedFile._(f)];
    final paths = list<String>('paths'), own = {for (final f in files) ?f.path};
    final text = m['text'] as String?;
    return DropContent(
      files: files,
      folders: [
        for (final p in paths)
          if (!own.contains(p)) p,
      ],
      paths: paths,
      text: text == null || text.isEmpty ? null : text,
      failed: list<String>('failed'),
    );
  }

  final List<DroppedFile> files;

  /// Folders on this computer, by their paths (on iOS only their names).
  final List<String> folders;

  /// Where the dropped files and folders are on this computer; empty when they come as data
  /// (a browser's image) or as copies made for the drop (Photos).
  final List<String> paths;

  final String? text;

  /// The names of files the other app didn't hand over.
  final List<String> failed;

  bool get isEmpty => files.isEmpty && folders.isEmpty && failed.isEmpty && text == null;

  /// Deletes the copies the system made for this drop.
  Future<void> discard() async {
    for (final file in files) {
      if (!file.temporary) continue;
      try {
        await File(file.path!).delete();
        await File(file.path!).parent.delete(); // refused while it holds another
      } on FileSystemException {
        // already gone
      }
    }
  }
}

/// One dropped file: its [bytes], or its [path] on this device, read only when it is wanted (a drop
/// on the terminal only types it).
final class DroppedFile {
  DroppedFile._(Map<Object?, Object?> m)
    : path = m['path'] as String?,
      bytes = m['bytes'] as Uint8List?,
      name = m['name'] as String?,
      extension = m['extension'] as String? ?? 'bin',
      isImage = m['image'] == true,
      temporary = m['temporary'] == true && m['path'] != null;

  final String? path;
  final Uint8List? bytes;
  final String? name;
  final String extension;
  final bool isImage;

  /// A copy made for this drop, deleted once it is used.
  final bool temporary;

  String fileName(DateTime now) => PastedFile.nameFor(name, extension, isImage: isImage, now: now);

  OutsideFile incoming(DateTime now) {
    // A name is one name: no folders in it.
    final name = fileName(now).replaceAll(RegExp(r'[/\\]'), ' ');
    return path == null ? OutsideFile.read(name, () async => bytes!) : OutsideFile.at(name, path!);
  }
}
