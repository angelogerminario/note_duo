import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:terminal_pty/terminal_pty.dart';
import 'package:vault/vault.dart' show nativePath;

export 'package:terminal_pty/terminal_pty.dart' show Pty;

// The Terminal tab's shell (internal 1174; built, internal 1222): a shell inside the app, on a
// terminal of its own, on computers. Phones and tablets have none, whatever their layout: iOS
// and Android let no app start a shell (an iPad's or an Android tablet's desktop-wide window
// included).

/// Starts the user's shell in a folder: their login shell on macOS and Linux, PowerShell on
/// Windows (`defaultShell`).
abstract interface class ShellHost {
  /// A shell started in [folder] (absolute), on a terminal of [columns] × [rows].
  Future<Pty> start(String folder, {required int columns, required int rows});
}

/// The computer's shell; null on phones and tablets (by the system the app runs on, not the
/// window's width). Tests override it.
final shellHostProvider = Provider<ShellHost?>(
  (ref) => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux when Pty.supported => const PtyShellHost(),
    _ => null,
  },
);

/// [ShellHost] through `terminal_pty`: the Mac app runs without the App Sandbox (internal
/// 1222), so its shell is the user's own (git, Homebrew).
final class PtyShellHost implements ShellHost {
  const PtyShellHost();

  @override
  Future<Pty> start(String folder, {required int columns, required int rows}) {
    final os = Platform.operatingSystem;
    final shell = defaultShell(
      os: os,
      environment: Platform.environment,
      exists: (path) => File(path).existsSync(),
      loginShell: loginShell(),
    );
    return Pty.start(
      shell.executable,
      arguments: shell.arguments,
      workingDirectory: nativePath(folder, windows: Platform.isWindows),
      environment: shellEnvironment(os, Platform.environment),
      columns: columns,
      rows: rows,
    );
  }
}
