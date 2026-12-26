import 'dart:io';
import 'dart:typed_data';

import 'posix_pty.dart';
import 'windows_pty.dart';

/// A C call that failed: what was tried and the system's error number.
class PtyException implements Exception {
  PtyException(this.message, this.errorNumber);

  final String message;
  final int errorNumber;

  @override
  String toString() => 'PtyException: $message (error $errorNumber)';
}

/// A program (a shell) on a terminal of its own: it sees a terminal of the size asked
/// ([start], [resize]); Ctrl-C typed reaches it. What it prints comes in [output]; what is
/// typed goes in with [write]. The caller's isolate never waits on it.
///
/// macOS and Linux: a pseudo-terminal ([PosixPty]); Windows: a pseudo console (ConPTY,
/// Windows 10 1809 and later: [WindowsPty]).
abstract interface class Pty {
  /// Whether this system can start one.
  static bool get supported => Platform.isMacOS || Platform.isLinux || Platform.isWindows;

  /// Starts [executable] with [arguments], in [workingDirectory], on a terminal of [columns] ×
  /// [rows]. [environment] is the whole of its environment (nothing is added); null passes
  /// this process's own. macOS and Linux look [executable] up on `PATH` when it has no `/`;
  /// Windows looks it up as `CreateProcess` does (the app's folder, the system's, `PATH`).
  static Future<Pty> start(
    String executable, {
    List<String> arguments = const [],
    String? workingDirectory,
    Map<String, String>? environment,
    int columns = 80,
    int rows = 24,
  }) {
    if (!supported) throw UnsupportedError('No terminal on ${Platform.operatingSystem}');
    if (Platform.isWindows) {
      return WindowsPty.start(
        executable,
        arguments: arguments,
        workingDirectory: workingDirectory,
        environment: environment,
        columns: columns,
        rows: rows,
      );
    }
    return PosixPty.start(
      executable,
      arguments: arguments,
      workingDirectory: workingDirectory,
      environment: environment ?? Platform.environment,
      columns: columns,
      rows: rows,
    );
  }

  /// The program's process id.
  int get pid;

  /// What it prints (and the terminal echoes), as it comes; done when it has exited.
  /// Not read, or paused, it makes the program wait after a while, as a terminal does.
  Stream<Uint8List> get output;

  /// Its exit code once it has exited: negative for the signal that ended it (macOS, Linux);
  /// null when it couldn't be read.
  Future<int?> get exitCode;

  /// Types [bytes] into it (keys as a terminal sends them: `\r` for Return, 3 for Ctrl-C).
  void write(List<int> bytes);

  /// The terminal is now [columns] × [rows]: the program is told.
  void resize(int columns, int rows);

  /// Ends it at once ([signal] on macOS and Linux; Windows ends the process).
  void kill([ProcessSignal signal = ProcessSignal.sigterm]);

  /// Ends it and lets the terminal go once it has exited.
  Future<void> close();
}
