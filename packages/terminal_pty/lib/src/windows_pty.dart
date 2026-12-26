import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'kernel32.dart';
import 'output_window.dart';
import 'pty.dart';
import 'shell.dart';

/// [Pty] on Windows: a pseudo console (ConPTY, Windows 10 1809 and later) between two pipes.
///
/// Three worker isolates, as each call blocks: one reads what the console prints, one waits for
/// the program to end, one writes what is typed and owns the console (its size, its closing),
/// so the console is never resized after it is closed.
final class WindowsPty implements Pty {
  WindowsPty._(this.pid, this._process, this._writer, this._taken, this._output);

  /// [Pty.start] here.
  static Future<WindowsPty> start(
    String executable, {
    required List<String> arguments,
    required String? workingDirectory,
    required Map<String, String>? environment,
    required int columns,
    required int rows,
  }) async {
    final s = _spawn(executable, arguments, workingDirectory, environment, columns, rows);
    final fromWriter = ReceivePort();
    await Isolate.spawn(_writeLoop, (input: s.input, console: s.console, port: fromWriter.sendPort));
    final output = StreamController<Uint8List>();
    final writer = await fromWriter.first as SendPort;
    final fromReader = ReceivePort();
    await Isolate.spawn(_readLoop, (handle: s.output, port: fromReader.sendPort));
    final reader = StreamIterator<Object?>(fromReader);
    await reader.moveNext();
    final pty = WindowsPty._(s.pid, s.process, writer, reader.current! as SendPort, output);

    var read = false, ended = false;
    int? code;
    void finish() {
      if (!read || !ended || pty._exit.isCompleted) return;
      unawaited(output.close());
      pty._exit.complete(code);
    }

    Future<void> readAll() async {
      while (await reader.moveNext()) {
        final message = reader.current;
        if (message is! TransferableTypedData) break;
        output.add(message.materialize().asUint8List());
      }
      fromReader.close();
      read = true;
      finish();
    }

    unawaited(readAll());
    final fromWaiter = ReceivePort();
    fromWaiter.listen((message) {
      fromWaiter.close();
      code = (message as (int?,)).$1;
      ended = true;
      pty._ended();
      finish();
    });
    await Isolate.spawn(_waitLoop, (process: s.process, port: fromWaiter.sendPort));
    return pty;
  }

  @override
  final int pid;

  final int _process;
  final SendPort _writer;

  /// Told what of [output] was read ([outputAhead]).
  final SendPort _taken;
  final StreamController<Uint8List> _output;
  final _exit = Completer<int?>();
  var _closed = false, _gone = false;

  /// The program has ended: its handle goes, and the console with it (the reader then reads
  /// the end of what it printed).
  void _ended() {
    _gone = true;
    closeHandle(_process);
    _writer.send(null);
  }

  @override
  late final Stream<Uint8List> output = _output.stream.map((bytes) {
    _taken.send(bytes.length);
    return bytes;
  });

  @override
  Future<int?> get exitCode => _exit.future;

  @override
  void write(List<int> bytes) {
    if (_closed || _gone || bytes.isEmpty) return;
    _writer.send(TransferableTypedData.fromList([Uint8List.fromList(bytes)]));
  }

  @override
  void resize(int columns, int rows) {
    if (_gone) return;
    _writer.send((columns, rows));
  }

  /// Windows has no signals to send: the process is ended ([signal] is not used).
  @override
  void kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_gone) terminateProcess(_process, 1);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _taken.send(null);
    kill();
    await _exit.future.timeout(const Duration(seconds: 2), onTimeout: () => null);
  }
}

/// Makes the console and its two pipes, and starts the program on it.
({int pid, int process, int console, int input, int output}) _spawn(
  String executable,
  List<String> arguments,
  String? folder,
  Map<String, String>? environment,
  int columns,
  int rows,
) => using((arena) {
  final inRead = arena<IntPtr>(), inWrite = arena<IntPtr>();
  final outRead = arena<IntPtr>(), outWrite = arena<IntPtr>();
  if (createPipe(inRead, inWrite, nullptr, 0) == 0) throw PtyException('CreatePipe', getLastError());
  if (createPipe(outRead, outWrite, nullptr, 0) == 0) {
    final error = getLastError();
    closeHandle(inRead.value);
    closeHandle(inWrite.value);
    throw PtyException('CreatePipe', error);
  }
  final size = arena<Coord>();
  size.ref
    ..x = columns
    ..y = rows;
  final console = arena<IntPtr>();
  final result = createPseudoConsole(size.ref, inRead.value, outWrite.value, 0, console);
  // The console keeps its own copies of its ends of the pipes.
  closeHandle(inRead.value);
  closeHandle(outWrite.value);
  if (result != 0) {
    closeHandle(inWrite.value);
    closeHandle(outRead.value);
    throw PtyException('CreatePseudoConsole', result);
  }
  try {
    final listSize = arena<Size>();
    initializeProcThreadAttributeList(nullptr, 1, 0, listSize); // asks the size it needs
    final list = arena<Uint8>(listSize.value).cast<Void>();
    if (initializeProcThreadAttributeList(list, 1, 0, listSize) == 0) {
      throw PtyException('InitializeProcThreadAttributeList', getLastError());
    }
    try {
      final attached = updateProcThreadAttribute(
        list,
        0,
        procThreadAttributePseudoConsole,
        Pointer.fromAddress(console.value), // the console's handle itself, not its address
        sizeOf<IntPtr>(),
        nullptr,
        nullptr,
      );
      if (attached == 0) throw PtyException('UpdateProcThreadAttribute', getLastError());
      final info = arena<StartupInfoEx>();
      info.ref.startupInfo
        ..cb = sizeOf<StartupInfoEx>()
        // No standard handles of the app's own (a console it was started from, a log file):
        // the program's are the console's.
        ..flags = startfUseStdHandles
        ..stdInput = invalidHandle
        ..stdOutput = invalidHandle
        ..stdError = invalidHandle;
      info.ref.attributeList = list;
      final process = arena<ProcessInformation>();
      final started = createProcess(
        nullptr,
        windowsCommandLine(executable, arguments).toNativeUtf16(allocator: arena).cast(),
        nullptr,
        nullptr,
        0,
        extendedStartupInfoPresent | createUnicodeEnvironment,
        environment == null
            ? nullptr
            : windowsEnvironmentBlock(environment).toNativeUtf16(allocator: arena).cast(),
        folder == null ? nullptr : folder.toNativeUtf16(allocator: arena).cast(),
        info,
        process,
      );
      if (started == 0) throw PtyException('CreateProcess $executable', getLastError());
      closeHandle(process.ref.thread);
      return (
        pid: process.ref.processId,
        process: process.ref.process,
        console: console.value,
        input: inWrite.value,
        output: outRead.value,
      );
    } finally {
      deleteProcThreadAttributeList(list);
    }
  } catch (_) {
    closePseudoConsole(console.value);
    closeHandle(inWrite.value);
    closeHandle(outRead.value);
    rethrow;
  }
});

/// The reading isolate: what the console prints, until it is closed; then null.
Future<void> _readLoop(({int handle, SendPort port}) job) async {
  final window = OutputWindow();
  job.port.send(window.port);
  final buffer = malloc<Uint8>(65536);
  final count = malloc<Uint32>();
  while (readFile(job.handle, buffer, 65536, count, nullptr) != 0 && count.value > 0) {
    job.port.send(TransferableTypedData.fromList([Uint8List.fromList(buffer.asTypedList(count.value))]));
    await window.sent(count.value);
  }
  malloc
    ..free(buffer)
    ..free(count);
  window.close();
  closeHandle(job.handle);
  job.port.send(null);
}

/// The waiting isolate: the program's exit code once it has ended (a record, as the reader's).
void _waitLoop(({int process, SendPort port}) job) {
  waitForSingleObject(job.process, infinite);
  final code = malloc<Uint32>();
  final int? exit = getExitCodeProcess(job.process, code) != 0 ? code.value : null;
  malloc.free(code);
  job.port.send((exit,));
}

/// The writing isolate: writes what it is sent, in order; a `(columns, rows)` resizes the
/// console; null closes the console (the reader then sees the end) and ends.
Future<void> _writeLoop(({int input, int console, SendPort port}) job) async {
  final inbox = ReceivePort();
  job.port.send(inbox.sendPort);
  final buffer = malloc<Uint8>(65536);
  final count = malloc<Uint32>();
  final size = malloc<Coord>();
  await for (final message in inbox) {
    if (message case (final int columns, final int rows)) {
      size.ref
        ..x = columns
        ..y = rows;
      resizePseudoConsole(job.console, size.ref);
      continue;
    }
    if (message is! TransferableTypedData) break;
    final bytes = message.materialize().asUint8List();
    for (var at = 0; at < bytes.length;) {
      final chunk = bytes.length - at > 65536 ? 65536 : bytes.length - at;
      buffer.asTypedList(chunk).setRange(0, chunk, bytes, at);
      if (writeFile(job.input, buffer, chunk, count, nullptr) == 0) break; // gone: drop the rest
      at += count.value;
    }
  }
  closePseudoConsole(job.console);
  closeHandle(job.input);
  malloc
    ..free(buffer)
    ..free(count)
    ..free(size);
  inbox.close();
}
