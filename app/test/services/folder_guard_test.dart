// Which picked folders may be edited: every one that can be written to; which paths are one folder.
// Real temporary folders.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/folder_guard.dart';

import 'support.dart';

void main() {
  test('a plain folder, one with a git repository: edited, and the look leaves nothing behind', () async {
    final root = await tempFolder('Plain', {'A.md': 'a', 'Sub/B.md': 'b', '.git/HEAD': 'ref'});
    final before = await filesUnder(root);
    expect(await folderCanBeEdited(root), isTrue);
    expect(await folderCanBeEdited('$root/Sub'), isTrue);
    expect(await filesUnder(root), before);
  });

  test('a folder that can’t be written to, or is gone, isn’t edited', testOn: '!windows', () async {
    final root = await tempFolder('Locked', {'A.md': 'a'});
    await Process.run('chmod', ['555', root]);
    addTearDown(() => Process.run('chmod', ['755', root]));
    expect(await folderCanBeEdited(root), isFalse);
    expect(await folderCanBeEdited('$root/missing'), isFalse);
  });

  test('one folder, however it is written; two folders are two', () async {
    final root = await tempFolder('Notes', {'Sub/B.md': 'b'});
    final other = await tempFolder('Notes', {});
    final parent = File(root).parent.path;
    expect(await sameFolder(root, '$root/'), isTrue);
    expect(await sameFolder(root, '$root/Sub/..'), isTrue);
    if (!Platform.isWindows) {
      await Link('$parent/Link').create(root);
      expect(await sameFolder('$parent/Link', root), isTrue);
    }
    // Where the disk keeps case apart these are two folders, and there is only one.
    expect(await sameFolder('$parent/NOTES', root), await Directory('$parent/NOTES').exists());

    expect(await sameFolder(root, other), isFalse);
    expect(await sameFolder(root, parent), isFalse);
    expect(await sameFolder(root, '$root/Sub'), isFalse);
    expect(await sameFolder(root, '$parent/gone'), isFalse);
  });

  test('a folder that can’t be looked at goes by its path', () async {
    expect(await sameFolder('/nowhere/Notes', '/nowhere/Notes/'), isTrue);
    expect(await sameFolder('/nowhere/Notes', '/nowhere/notes'), isFalse);
    final apple = Platform.isMacOS || Platform.isIOS;
    expect(await sameFolder('/private/var/nowhere/Notes', '/var/nowhere/Notes'), apple);
    expect(await sameFolder('/private/nowhere/Notes', '/nowhere/Notes'), isFalse);
  });
}
