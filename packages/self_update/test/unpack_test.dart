// The archive: every way out of its folder is refused before a file is written.
import 'dart:convert';
import 'dart:io';

import 'package:self_update/self_update.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late String temp;
  late Directory into;
  setUp(() {
    temp = tempFolder().path;
    into = Directory('$temp/a/b/new');
    into.parent.createSync(recursive: true);
  });

  /// Refused with [words], and nothing written anywhere.
  Future<void> refused(File archive, String words) async {
    await expectLater(unpackUpdate(archive, into), refuses(words));
    expect(into.existsSync(), isFalse);
    final there = Directory('$temp/a').listSync(recursive: true);
    expect(there.map((e) => e.path.replaceAll(r'\', '/')), [into.parent.path.replaceAll(r'\', '/')]);
  }

  test('packed by tar: every file, and its programs can run', () async {
    final app = makeApp(
      '$temp/note-duo',
      more: {'data/${'long/' * 30}name': 'deep', 'data/More paper%20.txt': ''},
    );
    Process.runSync('chmod', ['755', '${app.folder}/note_duo']);
    final info = await unpackUpdate(tarOf(app, '$temp/app.tar.gz'), into);
    expect(info.files, app.info.files);
    for (final name in info.files) {
      expect(File('${into.path}/$name').readAsBytesSync(), File('${app.folder}/$name').readAsBytesSync());
    }
    expect(File('${into.path}/note_duo').statSync().modeString(), 'rwxr-xr-x');
    expect(File('${into.path}/data/icon.png').statSync().mode & 0x49, 0);
  }, testOn: '!windows');

  const ways = [
    'app/../../out', '../out', '/tmp/out', 'app/..', 'app/./x', 'app//x', r'app\..\..\out', r'app/C:\out', //
    'C:/out',
    'app/a:stream',
    'app/con',
    'app/NUL.txt',
    'app/x.',
    'app/x ',
    'app/line\nbreak',
    'app/caf\u00e9',
  ];
  for (final way in ways) {
    test('refused: ${jsonEncode(way)}', () async {
      await refused(hostileTar('$temp/x.tar.gz', [entry('app/fine'), entry(way)]), 'The archive');
      await refused(
        hostileTar('$temp/x.tar.gz', [entry('app/fine'), entry('$way/', text: '', type: '5')]),
        'The archive has a folder with',
      );
    });
  }

  test('refused: links of both kinds, devices, pipes', () async {
    for (final (type, to) in [
      ('2', '/etc'),
      ('2', 'fine'),
      ('1', 'app/fine'),
      ('3', ''),
      ('4', ''),
      ('6', ''),
    ]) {
      final link = entry('app/link', text: '', type: type, linkTo: to);
      await refused(
        hostileTar('$temp/x.tar.gz', [entry('app/fine'), link, entry('app/link/x')]),
        'The archive has',
      );
    }
  });

  test('refused: two folders, a name twice, no list, a list that differs, no archive at all', () async {
    await refused(hostileTar('$temp/x.tar.gz', [entry('app/a'), entry('other/b')]), 'not one folder');
    await refused(hostileTar('$temp/x.tar.gz', [entry('app/a'), entry('app/A')]), 'twice');
    await refused(File('$temp/x')..writeAsStringSync('hello'), 'The archive');
    await refused(File('$temp/x')..writeAsBytesSync([0x1f, 0x8b, 1, 2, 3]), 'can’t be read');
    await refused(File('$temp/x')..writeAsBytesSync([]), 'The archive');

    await expectLater(
      unpackUpdate(hostileTar('$temp/x.tar.gz', [entry('app/a')]), into),
      refuses('no package.json'),
    );
    into.deleteSync(recursive: true);
    final app = makeApp('$temp/note-duo');
    File('${app.folder}/extra').writeAsStringSync('not listed');
    await expectLater(unpackUpdate(tarOf(app, '$temp/y.tar.gz'), into), refuses('not the ones it lists'));
  }, testOn: '!windows');

  test('refused: more than it may unpack to, stopped on the way', () async {
    final app = makeApp('$temp/note-duo', more: {'data/zeros': '0' * (4 << 20)});
    final archive = tarOf(app, '$temp/x.tar.gz');
    expect(archive.lengthSync(), lessThan(100000));
    await expectLater(unpackUpdate(archive, into, mostBytes: 1 << 20), refuses('too much'));
    expect(into.existsSync(), isFalse);
  }, testOn: '!windows');

  test('never into a folder that is there, or a link', () async {
    final app = makeApp('$temp/note-duo');
    final archive = tarOf(app, '$temp/x.tar.gz');
    Link(into.path).createSync('$temp/elsewhere');
    await expectLater(unpackUpdate(archive, into), refuses('there already'));
    expect(Directory('$temp/elsewhere').existsSync(), isFalse);
  }, testOn: '!windows');
}
