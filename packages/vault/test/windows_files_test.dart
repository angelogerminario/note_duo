import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/src/io_errors.dart';
import 'package:vault/vault.dart';

void main() {
  test('names Windows refuses, and the ones it takes', () {
    for (final name in [
      'CON',
      'con.md',
      'Nul.tar.gz',
      'com1',
      'LPT9.txt',
      'What?.md',
      'a:b.md',
      'a*',
      'end.',
      'end ',
    ]) {
      expect(windowsRefusesName(name), isTrue, reason: name);
    }
    for (final name in ['Con te.md', 'console.md', 'com10.md', 'note.md', '.gitkeep', 'è.md', 'a#b.md']) {
      expect(windowsRefusesName(name), isFalse, reason: name);
    }
    expect(windowsRefusesPath('Notes/aux/a.md'), isTrue);
    expect(windowsRefusesPath('Notes/auxiliary/a.md'), isFalse);
  });

  test('a device name is a problem on Windows only', () {
    expect(fileNameProblem('Con.md', windows: true), contains('Windows'));
    expect(fileNameProblem('Con.md', windows: false), isNull);
  });

  test('a listed name: after the last separator Windows or not', () {
    expect(listedName(r'C:/Users/me/Vault\Note.md', windows: true), 'Note.md');
    expect(listedName(r'C:\Users\me\Vault', windows: true), 'Vault');
    expect(listedName(r'/vault/a\b.md', windows: false), r'a\b.md');
    expect(withSlashes(r'C:\Users\me', windows: true), 'C:/Users/me');
  });

  test("the system's error numbers", () {
    expect(fsErrorKind(3, windows: true), FsErrorKind.notFound);
    expect(fsErrorKind(183, windows: true), FsErrorKind.exists);
    expect(fsErrorKind(5, windows: true), FsErrorKind.denied);
    expect(fsErrorKind(39, windows: false), FsErrorKind.exists);
    expect(fsErrorKind(13, windows: false), FsErrorKind.denied);
    expect(fsErrorKind(null, notFound: true), FsErrorKind.notFound);
  });

  group('a file another program has open', () {
    const busy = FileSystemException('rename', 'a.md', OSError('in use', 32));
    final waits = <Duration>[];
    Future<void> pause(Duration wait) async => waits.add(wait);
    setUp(waits.clear);

    test('is tried again on Windows until it is free', () async {
      var tries = 0;
      final done = await whileShared(
        () async => ++tries < 3 ? throw busy : 'done',
        windows: true,
        pause: pause,
      );
      expect((done, tries, waits.length), ('done', 3, 2));
      tries = 0;
      expect(whileSharedSync(() => ++tries < 2 ? throw busy : tries, windows: true, pause: waits.add), 2);
    });

    test('fails in the end, and at once for any other error or system', () async {
      await expectLater(
        whileShared<void>(() async => throw busy, windows: true, pause: pause),
        throwsA(busy),
      );
      expect(waits, hasLength(3));
      waits.clear();
      await expectLater(
        whileShared<void>(() async => throw busy, windows: false, pause: pause),
        throwsA(busy),
      );
      const gone = FileSystemException('rename', 'a.md', OSError('gone', 2));
      await expectLater(
        whileShared<void>(() async => throw gone, windows: true, pause: pause),
        throwsA(gone),
      );
      expect(waits, isEmpty);
    });
  });
}
