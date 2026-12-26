import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'libc.dart';
import 'output_window.dart';
import 'pty.dart';

/// [Pty] on macOS and Linux: a pseudo-terminal of its own; the program sees its own session
/// and controlling terminal (Ctrl-C reaches it), its signals back at their defaults.
///
/// Reading and writing run in two worker isolates (each blocks on the terminal), so the
/// caller's isolate never waits.
final class PosixPty implements Pty {
  PosixPty._(this.pid, this._master, this._output, this._writer, this._taken, this._exit);

  /// [Pty.start] here.
  static Future<PosixPty> start(
    String executable, {
    required List<String> arguments,
    required String? workingDirectory,
    required Map<String, String> environment,
    required int columns,
    required int rows,
  }) async {
    final (:pid, :master) = _spawn(executable, arguments, workingDirectory, environment, columns, rows);
    final output = StreamController<Uint8List>();
    final exit = Completer<int?>();
    final fromReader = ReceivePort();
    final window = Completer<SendPort>();
    fromReader.listen((message) {
      switch (message) {
        case final SendPort taken:
          window.complete(taken);
        case final TransferableTypedData data:
          output.add(data.materialize().asUint8List());
        case (final int? code,):
          fromReader.close();
          output.close();
          exit.complete(code);
      }
    });
    await Isolate.spawn(_readLoop, (fd: master, pid: pid, port: fromReader.sendPort));
    final fromWriter = ReceivePort();
    await Isolate.spawn(_writeLoop, (fd: master, port: fromWriter.sendPort));
    final writer = await fromWriter.first as SendPort;
    return PosixPty._(pid, master, output, writer, await window.future, exit);
  }

  /// Its process group's and session's id too.
  @override
  final int pid;

  final int _master;
  final StreamController<Uint8List> _output;
  final SendPort _writer;

  /// Told what of [output] was read ([outputAhead]).
  final SendPort _taken;
  final Completer<int?> _exit;
  var _closed = false;

  @override
  late final Stream<Uint8List> output = _output.stream.map((bytes) {
    _taken.send(bytes.length);
    return bytes;
  });

  @override
  Future<int?> get exitCode => _exit.future;

  @override
  void write(List<int> bytes) {
    if (_closed || bytes.isEmpty) return;
    _writer.send(TransferableTypedData.fromList([Uint8List.fromList(bytes)]));
  }

  /// The program is told by SIGWINCH.
  @override
  void resize(int columns, int rows) {
    if (_closed) return;
    final size = calloc<Uint16>(4);
    size[0] = rows;
    size[1] = columns;
    ioctlPointer(_master, tiocswinsz, size.cast());
    calloc.free(size);
  }

  /// To its whole process group (what it started too).
  @override
  void kill([ProcessSignal signal = ProcessSignal.sigterm]) => killPid(-pid, signal.signalNumber);

  /// A hang-up, then a kill if it is still there after a second.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _writer.send(null);
    _taken.send(null);
    if (!_exit.isCompleted) {
      killPid(-pid, sighup);
      await _exit.future.timeout(
        const Duration(seconds: 1),
        onTimeout: () {
          killPid(-pid, sigkill);
          return _exit.future;
        },
      );
    }
    closeFd(_master);
  }
}

/// Opens a terminal pair and starts the program on its far side.
({int pid, int master}) _spawn(
  String executable,
  List<String> arguments,
  String? folder,
  Map<String, String> environment,
  int columns,
  int rows,
) {
  final master = posixOpenpt(oRdwr | oNoctty);
  if (master < 0) throw PtyException('posix_openpt', errno);
  return using((arena) {
    void check(int result, String what) {
      if (result == 0) return;
      final error = result > 0 ? result : errno;
      closeFd(master);
      throw PtyException(what, error);
    }

    check(grantpt(master), 'grantpt');
    check(unlockpt(master), 'unlockpt');
    final name = arena<Uint8>(256);
    check(ptsnameR(master, name, 256), 'ptsname_r');
    fcntlInt(master, fSetfd, fdCloexec);
    // The far side opened here first, sized, and kept open until the program has it: macOS
    // resets a terminal's size when its far side is first opened.
    final slave = openPath(name, oRdwr | oNoctty | oCloexec, 0);
    if (slave < 0) check(-1, 'open ${name.cast<Utf8>().toDartString()}');
    arena.onReleaseAll(() => closeFd(slave));
    final size = arena<Uint16>(4);
    size[0] = rows;
    size[1] = columns;
    ioctlPointer(slave, tiocswinsz, size.cast());

    // Where libc can't change the child's folder, a shell does it first.
    var program = executable, args = arguments;
    final chdir = spawnFileActionsAddChdir;
    if (folder != null && chdir == null) {
      program = '/bin/sh';
      args = ['-c', r'cd -- "$1" && shift && exec "$@"', 'sh', folder, executable, ...arguments];
    }

    // macOS's posix_spawn makes the child's session after it has opened the terminal, so the terminal
    // isn't the session's: no SIGWINCH, no Ctrl-C (bash takes it itself, zsh doesn't). A shell opens
    // it again first, then becomes the program.
    if (Platform.isMacOS) {
      final missing = _whyNotRun(executable, environment);
      if (missing != 0) {
        closeFd(master);
        throw PtyException('posix_spawn $executable', missing);
      }
      final terminal = name.cast<Utf8>().toDartString();
      args = ['-c', r'exec <>"$1" >&0 2>&0; shift; exec "$@"', 'sh', terminal, program, ...args];
      program = '/bin/sh';
    }

    final actions = arena<Uint8>(opaqueSize).cast<Void>();
    check(spawnFileActionsInit(actions), 'posix_spawn_file_actions_init');
    final attributes = arena<Uint8>(opaqueSize).cast<Void>();
    try {
      if (folder != null && chdir != null) check(chdir(actions, _c(arena, folder)), 'addchdir');
      check(spawnFileActionsAddOpen(actions, 0, name, oRdwr, 0), 'addopen');
      check(spawnFileActionsAddDup2(actions, 0, 1), 'adddup2');
      check(spawnFileActionsAddDup2(actions, 0, 2), 'adddup2');

      check(spawnAttrInit(attributes), 'posix_spawnattr_init');
      // Nothing blocked, and what the app ignores (a broken pipe) back to its default.
      final none = arena<Uint8>(opaqueSize);
      final defaults = arena<Uint8>(opaqueSize);
      for (final s in [sighup, sigint, sigquit, sigpipe, sigterm, sigchld, sigtstp, sigttin, sigttou]) {
        addSignal(defaults, s);
      }
      check(spawnAttrSetSigMask(attributes, none.cast()), 'setsigmask');
      check(spawnAttrSetSigDefault(attributes, defaults.cast()), 'setsigdefault');
      final flags =
          spawnSetSid | spawnSetSigDef | spawnSetSigMask | (Platform.isMacOS ? spawnCloexecDefault : 0);
      check(spawnAttrSetFlags(attributes, flags), 'posix_spawnattr_setflags');

      final argv = _cList(arena, [program, ...args]);
      final envp = _cList(arena, [for (final MapEntry(:key, :value) in environment.entries) '$key=$value']);
      final pid = arena<Int>();
      check(spawnp(pid, _c(arena, program), actions, attributes, argv, envp), 'posix_spawn $program');
      return (pid: pid.value, master: master);
    } finally {
      spawnFileActionsDestroy(actions);
      spawnAttrDestroy(attributes);
    }
  });
}

/// The system's error for a program that can't be started: 0 when it can. Looked up on `PATH`
/// when it has no `/`.
int _whyNotRun(String executable, Map<String, String> environment) {
  final places = executable.contains('/')
      ? [executable]
      : [for (final folder in (environment['PATH'] ?? '/usr/bin:/bin').split(':')) '$folder/$executable'];
  var why = 2; // ENOENT
  for (final place in places) {
    final stat = FileStat.statSync(place);
    if (stat.type == FileSystemEntityType.notFound) continue;
    if (stat.type == FileSystemEntityType.file && stat.mode & 0x49 != 0) return 0;
    why = 13; // EACCES
  }
  return why;
}

Pointer<Uint8> _c(Arena arena, String s) => s.toNativeUtf8(allocator: arena).cast();

Pointer<Pointer<Uint8>> _cList(Arena arena, List<String> strings) {
  final list = arena<Pointer<Uint8>>(strings.length + 1);
  for (var i = 0; i < strings.length; i++) {
    list[i] = _c(arena, strings[i]);
  }
  list[strings.length] = nullptr;
  return list;
}

/// The reading isolate: what the terminal gives, until the program's side closes; then its
/// exit code (a record, so it can't be taken for output).
Future<void> _readLoop(({int fd, int pid, SendPort port}) job) async {
  final window = OutputWindow();
  job.port.send(window.port);
  final buffer = malloc<Uint8>(65536);
  for (;;) {
    final n = readFd(job.fd, buffer, 65536);
    if (n > 0) {
      job.port.send(TransferableTypedData.fromList([Uint8List.fromList(buffer.asTypedList(n))]));
      await window.sent(n);
    } else if (n < 0 && errno == eintr) {
      continue;
    } else {
      break; // 0, or EIO: every program on the terminal has closed it
    }
  }
  window.close();
  malloc.free(buffer);
  final status = malloc<Int>();
  int got;
  do {
    got = waitPid(job.pid, status, 0);
  } while (got < 0 && errno == eintr);
  final s = status.value;
  malloc.free(status);
  // Exited: its code; killed: minus the signal (as dart:io's Process).
  final int? code = got != job.pid ? null : ((s & 0x7f) == 0 ? (s >> 8) & 0xff : -(s & 0x7f));
  job.port.send((code,));
}

/// The writing isolate: writes what it is sent, in order, until it is sent null.
Future<void> _writeLoop(({int fd, SendPort port}) job) async {
  final inbox = ReceivePort();
  job.port.send(inbox.sendPort);
  final buffer = malloc<Uint8>(65536);
  await for (final message in inbox) {
    if (message is! TransferableTypedData) break;
    final bytes = message.materialize().asUint8List();
    for (var at = 0; at < bytes.length;) {
      final chunk = bytes.length - at > 65536 ? 65536 : bytes.length - at;
      buffer.asTypedList(chunk).setRange(0, chunk, bytes, at);
      final n = writeFd(job.fd, buffer, chunk);
      if (n < 0) {
        if (errno == eintr) continue;
        at = bytes.length; // gone: drop the rest
      } else {
        at += n;
      }
    }
  }
  malloc.free(buffer);
  inbox.close();
}

/// The user's login shell from the system's user database (what the Mac's Terminal starts);
/// null where there is none. macOS and Linux.
String? posixLoginShell() {
  final entry = getpwuid(getuid());
  if (entry == nullptr) return null;
  final shell = entry.cast<Pointer<Utf8>>()[passwdShellField];
  return shell == nullptr ? null : shell.toDartString();
}
