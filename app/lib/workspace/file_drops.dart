import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:duo_ui/duo_ui.dart' show Notices;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/widgets.dart' show Key, VoidCallback;
import 'package:vault/vault.dart';

import '../platform/external_drop.dart';
import '../services/dropped_folders.dart';
import '../services/services.dart';

// Files dropped from other apps, the same way wherever they land (a note, a canvas, the file list):
// what the label beside the pointer says, the files saved one by one, the notice after it.

/// Whether a dropped folder can be read: on a computer.
bool get _foldersCome => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// What dropping [drag] on [place] ("Travel", "this note") does. [folders]: the place takes them;
/// [text]: what text dropped there does, null where it can't go.
DropHint addHint(ExternalDrag drag, String place, {bool folders = false, String? text}) {
  if (drag.isText) return text == null ? const DropHint.refused('Only files can go here') : DropHint(text);
  if (drag.onlyFolders && !(folders && _foldersCome)) {
    return DropHint.refused(
      _foldersCome ? 'Folders can only go in the file list' : 'Folders can’t be added on this device',
    );
  }
  final files = drag.files ?? 0, dirs = drag.folders ?? 0;
  final what = files + dirs < 2 ? '' : '${_count(files, dirs)} ';
  return DropHint('Add ${what}to $place');
}

String _count(int files, int folders) => switch ((files, folders)) {
  (final n, 0) => n == 1 ? '1 file' : '$n files',
  (0, final n) => n == 1 ? '1 folder' : '$n folders',
  (final a, final b) => '${a + b} items',
};

/// [folder] as a [addHint] place.
String placeName(VaultPath folder) => folder.isRoot ? 'the vault' : folder.name;

/// How long a drop works before a notice says so.
const dropNoticeDelay = Duration(milliseconds: 600);

/// Saves [drop]'s files with [save], one at a time, telling in a notice when it takes a while, what was
/// added to [place] and what failed. The paths added, else the drop's text when it has no files.
Future<({List<VaultPath> added, String? text})> takeDrop(
  Notices notices,
  ExternalDrop drop, {
  required String place,
  bool folders = false,
  required Future<ImportResult> Function(List<OutsideFile> files) save,
}) async {
  const none = <VaultPath>[];
  VoidCallback? working;
  final slow = Timer(dropNoticeDelay, () {
    final files = drop.drag.files ?? 0, dirs = drop.drag.folders ?? 0;
    final what = files + dirs == 0 ? 'files' : _count(files, dirs);
    working = notices.working('Adding $what to $place…', key: const Key('drop-working'));
  });
  void say(String message, {bool failed = false}) =>
      notices.say(message, key: Key(failed ? 'drop-failed' : 'drop-done'));
  DropContent? content;
  try {
    content = await drop.content;
    if (content.files.isEmpty && content.folders.isEmpty && content.failed.isEmpty) {
      if (content.text == null) say('There was nothing to add');
      return (added: none, text: content.text);
    }
    final now = DateTime.now(), takesFolders = folders && _foldersCome;
    final result = await save([
      for (final file in content.files) file.incoming(now),
      if (takesFolders) ...await filesInFolders(content.folders),
    ]);
    final left = takesFolders
        ? const <String>[]
        : [for (final f in content.folders) f.split(RegExp(r'[/\\]')).last];
    final failed = [...result.failed, ...content.failed, ...left];
    // A web page's picture that didn't come, but its address did.
    if (result.added.isEmpty && content.text != null) return (added: none, text: content.text);
    final done = result.added.isEmpty ? null : 'Added ${_names(result.added.map((p) => p.name))} to $place';
    if (failed.isEmpty) {
      const hidden = 'Hidden files can’t be added';
      say(result.skipped > 0 ? (done == null ? hidden : '$done. $hidden.') : done ?? 'There was nothing to add');
    } else {
      final why = result.failed.isNotEmpty && result.error != null
          ? _reason(result.error!)
          : left.isNotEmpty
          ? 'Folders can’t go here.'
          : 'The other app didn’t hand it over.';
      say('${done == null ? '' : '$done. '}Couldn’t add ${_names(failed)}. $why', failed: true);
    }
    return (added: result.added, text: null);
  } on TooManyFiles {
    say('That folder has more than $droppedFolderLimit files. Add it in parts.', failed: true);
  } on Object catch (error) {
    say('Couldn’t add the files. ${_reason(error)}', failed: true);
  } finally {
    slow.cancel();
    working?.call();
    unawaited(content?.discard());
  }
  return (added: none, text: null);
}

String _names(Iterable<String> names) => switch (names.toList()) {
  [final one] => one,
  [final one, final two] => '$one and $two',
  final many => '${many.length} files',
};

String _reason(Object error) => switch (error) {
  VaultAccessDenied() => 'The system didn’t allow it.',
  // Its message starts with the file's path, which the notice has named.
  VaultIoError(:final message) => _sentence(message.substring(message.lastIndexOf(': ') + 1).trim()),
  FileSystemException(:final message, :final osError) => _sentence(osError?.message ?? message),
  _ => describeFileError(error),
};

String _sentence(String words) => words.isEmpty
    ? 'It couldn’t be read.'
    : '${words[0].toUpperCase()}${words.substring(1)}${words.endsWith('.') ? '' : '.'}';
