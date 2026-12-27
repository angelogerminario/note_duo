// The .deb's start script (app/linux/runner/start.sh): the newest version opens, never somebody else's.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:self_update/self_update.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Directory temp;
  late File script;
  late String own;

  /// An app whose program says [says] and what it was given, and ends with [code].
  void app(String folder, String says, {required String build, int code = 0, bool packaged = false}) {
    final program = File('${temp.path}/program')
      ..writeAsStringSync('#!/bin/sh\necho "$says \$NOTE_DUO_START \$*"\nexit $code\n');
    Process.runSync('chmod', ['755', program.path]);
    makeApp(folder, build: build, program: program, packaged: packaged);
  }

  setUp(() {
    temp = tempFolder();
    own = InstalledApp.userPlace({'HOME': temp.path})!;
    script = File('${temp.path}/start.sh')
      ..writeAsStringSync(
        File(
          '../../app/linux/runner/start.sh',
        ).readAsStringSync().replaceFirst('package=/usr/lib/note-duo', "package='${temp.path}/lib/note-duo'"),
      );
    app('${temp.path}/lib/note-duo', 'package', build: oldBuild, packaged: true);
  });

  ProcessResult start({Map<String, String> more = const {}}) => Process.runSync(
    'sh',
    [script.path, 'a b'],
    environment: {'HOME': temp.path, 'PATH': '/usr/bin:/bin', ...more},
    includeParentEnvironment: false,
  );

  test('the package’s where there is no other, with what it was given', () {
    expect(start().stdout, 'package ${script.path} a b\n');
  });

  test('the user’s own when it is newer, not when it is older or the same', () {
    app(own, 'own', build: newBuild, code: 3);
    final done = start();
    expect(done.stdout, 'own ${script.path} a b\n');
    expect(done.exitCode, 3);
    app(own, 'own', build: oldBuild);
    expect(start().stdout, startsWith('package'));
    app(own, 'own', build: '202501010000');
    expect(start().stdout, startsWith('package'));
  });

  test('in XDG_DATA_HOME too, where the app puts it', () {
    final data = '${temp.path}/data';
    app(InstalledApp.userPlace({'XDG_DATA_HOME': data})!, 'data', build: newBuild);
    expect(start(more: {'XDG_DATA_HOME': data}).stdout, startsWith('data'));
    expect(start(more: {'XDG_DATA_HOME': 'data'}).stdout, startsWith('package'));
  });

  test('one that can’t start for want of a library: the package’s opens', () {
    app(own, 'own', build: newBuild, code: 127);
    expect('${start().stdout}'.trim().split('\n').last, startsWith('package'));
  });

  test('half a version, or one without its list, is left alone', () {
    app(own, 'own', build: newBuild);
    File('$own/data/package.json').deleteSync();
    expect(start().stdout, startsWith('package'));
  });
}
