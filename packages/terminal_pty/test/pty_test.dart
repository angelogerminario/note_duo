@TestOn('mac-os || linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:terminal_pty/terminal_pty.dart';
import 'package:test/test.dart';

/// A started program and all it printed so far, as text.
class _Run {
  _Run(this.pty) {
    pty.output.listen((bytes) => text.write(utf8.decode(bytes, allowMalformed: true)));
  }

  final Pty pty;
  final text = StringBuffer();

  /// Waits until [pattern] has been printed.
  Future<void> until(Pattern pattern) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!text.toString().contains(pattern)) {
      if (DateTime.now().isAfter(deadline)) fail('never printed "$pattern": "$text"');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
}

/// An exit code; on Linux it may be null too: Dart's own wait for its children can take it first.
Matcher _code(int code) => Platform.isLinux ? anyOf(code, isNull) : equals(code);

Future<_Run> _start(
  String executable,
  List<String> arguments, {
  int columns = 80,
  int rows = 24,
  String? folder,
}) async {
  final pty = await Pty.start(
    executable,
    arguments: arguments,
    workingDirectory: folder,
    environment: {'PATH': '/usr/bin:/bin', 'TERM': 'xterm-256color', 'LANG': 'en_US.UTF-8'},
    columns: columns,
    rows: rows,
  );
  addTearDown(pty.close);
  return _Run(pty);
}

void main() {
  test('it runs on a terminal of the size asked, in its own session', () async {
    final run = await _start(
      '/bin/sh',
      ['-c', r'test -t 0 && echo on-a-tty; stty size; echo term=$TERM'],
      columns: 100,
      rows: 30,
    );
    expect(await run.pty.exitCode, _code(0));
    await run.until('term=xterm-256color');
    expect(run.text.toString(), contains('on-a-tty'));
    expect(run.text.toString(), contains('30 100'));
  });

  test('what is typed reaches it, echoed by the terminal', () async {
    final run = await _start('/bin/cat', []);
    run.pty.write(utf8.encode('hello\r'));
    await run.until(RegExp('hello[\r\n]+hello'));
    run.pty.write([4]); // Ctrl-D: the end of its input
    expect(await run.pty.exitCode, _code(0));
  });

  test('endless output waits for its reader, who still gets a turn; it all comes; closing ends it', () async {
    final pty = await Pty.start('/usr/bin/yes', environment: {'PATH': '/usr/bin:/bin'});
    var read = 0, turns = 0;
    final sub = pty.output.listen((bytes) => read += bytes.length);
    final timer = Timer.periodic(const Duration(milliseconds: 10), (_) => turns++);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(turns, greaterThan(5));
    sub.pause();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    timer.cancel();
    expect(read, greaterThan(0));
    await pty.close().timeout(const Duration(seconds: 5));
    unawaited(sub.cancel());

    final run = await _start('/bin/sh', ['-c', 'head -c 1000000 /dev/zero | tr "\\0" x; echo; echo end']);
    await run.until('end');
    expect('x'.allMatches(run.text.toString()).length, 1000000);
  });

  test('a new size reaches it', () async {
    final run = await _start('/bin/sh', ['-c', 'echo ready; read x; stty size']);
    await run.until('ready');
    run.pty.resize(120, 40);
    run.pty.write([13]);
    await run.until('40 120');
  });

  // bash takes the terminal for its own by itself, zsh (the Mac's shell) doesn't: both are tried.
  for (final shell in ['/bin/sh', '/bin/zsh']) {
    test('$shell and what runs in it are told of a new size, and of Ctrl-C', () async {
      final run = await _start(shell, [
        '-c',
        r'''/bin/sh -c 'trap "stty size" WINCH; trap "echo caught; exit 7" INT; echo ready; while :; do sleep 0.05; done'; echo "ended $?"''',
      ]);
      await run.until('ready');
      run.pty.resize(120, 40);
      await run.until('40 120');
      run.pty.write([3]);
      await run.until('caught');
    }, skip: File(shell).existsSync() ? null : '$shell isn’t here');
  }

  test('Ctrl-C interrupts what runs, as a terminal\'s does', () async {
    final run = await _start('/bin/sh', [
      '-c',
      r'trap "echo caught; exit 7" INT; echo ready; while :; do sleep 0.05; done',
    ]);
    await run.until('ready');
    run.pty.write([3]);
    await run.until('caught');
    expect(await run.pty.exitCode, _code(7));
  });

  test('it starts in the folder given', () async {
    final folder = await Directory.systemTemp.createTemp('pty');
    addTearDown(() => folder.delete(recursive: true));
    final run = await _start('/bin/pwd', [], folder: folder.path);
    expect(await run.pty.exitCode, _code(0));
    await run.until(folder.resolveSymbolicLinksSync().split('/').last);
  });

  test('its exit code, or the signal that ended it; a broken pipe ends a program as usual', () async {
    expect(await (await _start('/bin/sh', ['-c', 'exit 3'])).pty.exitCode, _code(3));
    final sleeper = await _start('/bin/sleep', ['30']);
    sleeper.pty.kill();
    expect(await sleeper.pty.exitCode, _code(-ProcessSignal.sigterm.signalNumber));
    // `yes` stops quietly once `head` has read enough (SIGPIPE at its default, not ignored).
    final piped = await _start('/bin/sh', ['-c', 'yes | head -2; echo status=\${PIPESTATUS:-done}']);
    expect(await piped.pty.exitCode, _code(0));
    expect(piped.text.toString(), isNot(contains('Broken pipe')));
  });

  test('closed, it ends what runs on it', () async {
    final run = await _start('/bin/sh', ['-c', 'echo ready; sleep 30']);
    await run.until('ready');
    await run.pty.close();
    expect(await run.pty.exitCode.timeout(const Duration(seconds: 3)), isNot(0));
  });

  test('closed, a program that ignores the hang-up is killed, not waited for', () async {
    final run = await _start('/bin/sh', ['-c', 'trap "" HUP TERM; echo ready; while :; do sleep 1; done']);
    await run.until('ready');
    await run.pty.close().timeout(const Duration(seconds: 5));
    expect(await run.pty.exitCode, _code(-ProcessSignal.sigkill.signalNumber));
  });

  test('closed twice, typed into or resized after: nothing happens', () async {
    final run = await _start('/bin/cat', []);
    await run.pty.close();
    await run.pty.close();
    run.pty
      ..write(utf8.encode('late\r'))
      ..resize(100, 30);
    expect(run.text.toString(), isNot(contains('late')));
  });

  test('a program that isn’t there says which and the system’s error', () async {
    await expectLater(
      _start('/no/such/shell', []),
      throwsA(
        isA<PtyException>()
            .having((e) => e.errorNumber, 'errorNumber', 2 /* ENOENT */)
            .having((e) => '$e', 'words', contains('/no/such/shell')),
      ),
    );
  });

  test('a folder that isn’t there (a vault moved away) is refused, not another folder taken', () async {
    await expectLater(_start('/bin/pwd', [], folder: '/no/such/folder'), throwsA(isA<PtyException>()));
  });

  test('a long paste arrives whole and in order', () async {
    // Raw (no line editing, no echo): more than one write of 64 KB.
    final run = await _start('/bin/sh', ['-c', 'stty raw -echo; echo ready; head -c 200000 | cksum']);
    await run.until('ready');
    final bytes = [for (var i = 0; i < 200000; i++) 97 + i % 26];
    final folder = await Directory.systemTemp.createTemp('pty');
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/paste').writeAsBytes(bytes);
    run.pty.write(bytes);
    final sum = (await Process.run('/bin/sh', ['-c', 'cksum < "\$1"', 'sh', file.path])).stdout as String;
    await run.until(sum.trim());
  });

  test('the login shell is one that exists', () {
    final shell = loginShell();
    expect(shell, isNotNull);
    expect(File(shell!).existsSync(), isTrue);
  });
}
