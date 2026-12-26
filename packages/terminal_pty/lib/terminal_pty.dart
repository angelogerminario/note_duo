/// A shell on a terminal of its own, for the app's Terminal: a pseudo-terminal on macOS and
/// Linux (`posix_openpt`, `posix_spawn`), a pseudo console on Windows (ConPTY), through the
/// system's own C functions: no native build.
library;

import 'dart:io';

import 'src/posix_pty.dart' show posixLoginShell;

export 'src/pty.dart' show Pty, PtyException;
export 'src/shell.dart'
    show
        ShellCommand,
        canTypePath,
        defaultShell,
        shellEnvironment,
        shellPaths,
        windowsCommandLine,
        windowsEnvironmentBlock;

/// The user's login shell (macOS, Linux); null on Windows or where there is none.
String? loginShell() => Platform.isWindows ? null : posixLoginShell();
