// The Mac app without the App Sandbox has one home, Application Support; what its sandboxed copy
// kept in its container is moved there once (internal 1270), and what the app kept under its old id
// is copied to the new one's (internal 1606).
@TestOn('mac-os')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/app_directories.dart';
import 'package:note_duo/services/mac_home.dart';

void main() {
  const id = 'com.angelogerminario.noteduo', old = 'com.angelogerminario.noteduo.flutter';
  late String home, container, before, support;
  late List<Object> errors;

  setUp(() async {
    home = (await Directory.systemTemp.createTemp('mac_home')).path;
    container = '$home/Library/Containers/$old/Data';
    before = '$home/Library/Application Support/$old';
    support = '$home/Library/Application Support/$id';
    errors = [];
  });
  tearDown(() => Directory(home).delete(recursive: true));

  Future<AppDirectories> settle() =>
      settleMacHome(home: home, bundleId: id, onError: (e, _) => errors.add(e));

  Future<void> write(String path, String text) async {
    await File(path).create(recursive: true);
    await File(path).writeAsString(text);
  }

  /// What the sandboxed app left: two vaults, its registry and settings, an index.
  Future<void> sandboxed() async {
    await write('$container/Documents/notes/Plan.md', 'the plan');
    await write('$container/Documents/notes/.git/HEAD', 'ref: refs/heads/main');
    await write('$container/Documents/Work/Todo.md', '- [ ] one');
    await write('$container/Library/Application Support/$old/vaults.json', 'registry');
    await write('$container/Library/Application Support/$old/preferences.json', 'settings');
    await write('$container/Library/Application Support/$old/workspaces/a.json', 'tabs');
    await write('$container/Library/Caches/$old/indexes/a.sqlite', 'index');
  }

  void isNewHome(AppDirectories dirs) {
    expect(dirs.documents, '$support/Vaults');
    expect(dirs.support, support);
    expect(dirs.caches, '$home/Library/Caches/$id');
  }

  Future<void> everythingMoved() async {
    expect(await File('$support/Vaults/notes/Plan.md').readAsString(), 'the plan');
    expect(await File('$support/Vaults/notes/.git/HEAD').exists(), isTrue);
    expect(await File('$support/Vaults/Work/Todo.md').readAsString(), '- [ ] one');
    expect(await File('$support/vaults.json').readAsString(), 'registry');
    expect(await File('$support/preferences.json').readAsString(), 'settings');
    expect(await File('$support/workspaces/a.json').readAsString(), 'tabs');
  }

  Future<void> nothingMoved() async {
    expect(await File('$container/Documents/notes/Plan.md').readAsString(), 'the plan');
    expect(await File('$container/Documents/Work/Todo.md').readAsString(), '- [ ] one');
    expect(await File('$container/Library/Application Support/$old/vaults.json').exists(), isTrue);
    expect(await File('$container/Library/Application Support/$old/preferences.json').exists(), isTrue);
    expect(await File('$before/vaults.json').exists(), isFalse);
    expect(await File('$support/vaults.json').exists(), isFalse);
  }

  test('a Mac that never ran the sandboxed app: Application Support, never ~/Documents', () async {
    isNewHome(await settle());
    expect(await Directory('$home/Documents').exists(), isFalse);
    expect(errors, isEmpty);
  });

  test('a test build with an id of its own starts empty, the vaults stay where they are', () async {
    await sandboxed();
    const other = '$id.updatetest';
    final dirs = await settleMacHome(home: home, bundleId: other, onError: (e, _) => errors.add(e));
    expect(dirs.support, '$home/Library/Application Support/$other');
    expect(await Directory(dirs.support).exists(), isFalse);
    await nothingMoved();
    expect(errors, isEmpty);
  });

  test('the container’s vaults and settings move once; the next launch finds them', () async {
    await sandboxed();
    isNewHome(await settle());
    await everythingMoved();
    expect(await Directory('$container/Documents').list().isEmpty, isTrue);
    isNewHome(await settle());
    await everythingMoved();
    expect(errors, isEmpty);
  });

  test('a move cut short goes on at the next launch', () async {
    await sandboxed();
    // One vault moved, then the app was killed.
    await Directory('$before/Vaults').create(recursive: true);
    await Directory('$container/Documents/notes').rename('$before/Vaults/notes');
    isNewHome(await settle());
    await everythingMoved();
  });

  test('an old copy of the app run after the move doesn’t take the home back', () async {
    await sandboxed();
    await settle();
    await write('$container/Library/Application Support/$old/vaults.json', 'an empty registry');
    isNewHome(await settle());
    expect(await File('$support/vaults.json').readAsString(), 'registry');
  });

  test('a file already there is kept, the old one left; a vault already there stops the move', () async {
    await sandboxed();
    await write('$before/preferences.json', 'newer');
    await write('$before/Vaults/Work/Mine.md', 'another vault');
    expect((await settle()).documents, '$container/Documents');
    expect(errors, hasLength(1));
    await nothingMoved();
    expect(await File('$before/Vaults/Work/Mine.md').readAsString(), 'another vault');

    await Directory('$before/Vaults/Work').delete(recursive: true);
    isNewHome(await settle());
    expect(await File('$support/preferences.json').readAsString(), 'newer');
    expect(await File('$support/Vaults/Work/Todo.md').exists(), isTrue);
  });

  test('a step that fails undoes the ones before it: the container is used as it was', () async {
    await sandboxed();
    // The state's folder can't be written: the vaults move, then the settings can't.
    final locked = '$container/Library/Application Support/$old';
    await Process.run('chmod', ['555', locked]);
    final dirs = await settle();
    await Process.run('chmod', ['755', locked]);
    expect(dirs.documents, '$container/Documents');
    expect(dirs.support, locked);
    expect(errors, hasLength(1));
    await nothingMoved();
    expect(await Directory('$before/Vaults').list().isEmpty, isTrue);
  });

  test('a Documents that is a link (the user’s own folder) is left alone', () async {
    await sandboxed();
    await Directory('$container/Documents').rename('$home/Documents');
    await Link('$container/Documents').create('$home/Documents');
    expect((await settle()).documents, '$container/Documents');
    expect(errors, hasLength(1));
    expect(await File('$home/Documents/notes/Plan.md').exists(), isTrue);
  });

  group('the app’s old id', () {
    Future<void> oldHome() async {
      await write('$before/Vaults/notes/Plan.md', 'the plan');
      await write('$before/Vaults/notes/.git/HEAD', 'ref: refs/heads/main');
      await write('$before/Vaults/Work/Todo.md', '- [ ] one');
      await Link('$before/Vaults/notes/Todo link.md').create('../Work/Todo.md');
      await write('$before/vaults.json', 'registry');
      await write('$before/preferences.json', 'settings');
      await write('$before/workspaces/a.json', 'tabs');
    }

    /// Every file of the old home, with its words.
    Future<Map<String, String>> oldFiles() async => {
      await for (final f in Directory(before).list(recursive: true, followLinks: false))
        if (f is File) f.path: await f.readAsString(),
    };

    test('its home is copied once and stays as it was', () async {
      await oldHome();
      final was = await oldFiles();
      await Directory(support).create(recursive: true); // the system makes it, empty
      isNewHome(await settle());
      await everythingMoved();
      expect(await Link('$support/Vaults/notes/Todo link.md').target(), '../Work/Todo.md');
      expect(await oldFiles(), was);
      expect(await Directory('$support.copying').exists(), isFalse);

      // What changes afterwards is the new home's: it isn't copied again.
      await write('$support/Vaults/notes/Plan.md', 'a newer plan');
      isNewHome(await settle());
      expect(await File('$support/Vaults/notes/Plan.md').readAsString(), 'a newer plan');
      expect(await File('$before/Vaults/notes/Plan.md').readAsString(), 'the plan');
      expect(errors, isEmpty);
    });

    test('a copy cut short is made again', () async {
      await oldHome();
      await write('$support.copying/Vaults/notes/Plan.md', 'the pl');
      isNewHome(await settle());
      await everythingMoved();
    });

    test('when it can’t be copied, the old home is used', () async {
      await oldHome();
      final was = await oldFiles();
      await write('$support/Vaults/Mine/Mine.md', 'another vault');
      final dirs = await settle();
      expect(dirs.support, before);
      expect(dirs.documents, '$before/Vaults');
      expect(errors, hasLength(1));
      expect(await oldFiles(), was);
      expect(await File('$support/Vaults/Mine/Mine.md').readAsString(), 'another vault');
      expect(await Directory('$support.copying').exists(), isFalse);
    });
  });
}
