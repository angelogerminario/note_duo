/// Which shell a terminal starts, and with what, on each system: plain functions of the
/// system's name, its environment and its files, so each system's choice is tested anywhere.
library;

/// A program to start: its executable and its arguments.
typedef ShellCommand = ({String executable, List<String> arguments});

/// The user's shell for a terminal, on [os] (`Platform.operatingSystem`):
///
/// - Windows: PowerShell 7 (`pwsh.exe`) when it is installed (on `PATH` or in its usual
///   folder), else Windows PowerShell (`powershell.exe`, part of every Windows 10 and 11).
/// - macOS and Linux: the user's login shell ([loginShell], else `SHELL`), else zsh on macOS
///   and bash on Linux, as a login shell (`-l`: it reads `.zprofile`, where Homebrew and the
///   user's tools put themselves on `PATH`).
ShellCommand defaultShell({
  required String os,
  required Map<String, String> environment,
  required bool Function(String path) exists,
  String? loginShell,
}) {
  if (os == 'windows') {
    final env = _caseless(environment);
    final folders = (env['PATH'] ?? '').split(';').where((f) => f.isNotEmpty);
    final programFiles = env['PROGRAMFILES'];
    final pwsh = [
      for (final folder in folders) _join(folder, 'pwsh.exe'),
      if (programFiles != null) _join(programFiles, r'PowerShell\7\pwsh.exe'),
    ].where(exists).firstOrNull;
    final system = env['SYSTEMROOT'] ?? r'C:\Windows';
    return (
      executable: pwsh ?? _join(system, r'System32\WindowsPowerShell\v1.0\powershell.exe'),
      arguments: const ['-NoLogo'],
    );
  }
  final shell = [loginShell, environment['SHELL']].nonNulls.where((s) => s.startsWith('/') && exists(s));
  return (
    executable: shell.firstOrNull ?? (os == 'macos' ? '/bin/zsh' : '/bin/bash'),
    arguments: const ['-l'],
  );
}

/// The environment a terminal's shell starts with on macOS and Linux: [base] (the app's own)
/// with a terminal's names: `TERM` (xterm's, 256 colours), `COLORTERM` (24-bit colour), and
/// a UTF-8 `LANG` when nothing sets one (an app started from the Mac's Finder has none, and
/// the shell then shows accented letters as escapes): on Linux `C.UTF-8`, the one every system
/// has (`en_US.UTF-8` is there only where it was installed). Null on Windows: the console needs none
/// of them and the shell takes the app's own environment.
Map<String, String>? shellEnvironment(String os, Map<String, String> base) {
  if (os == 'windows') return null;
  final hasLocale = ['LC_ALL', 'LC_CTYPE', 'LANG'].any((k) => base[k]?.isNotEmpty ?? false);
  return {
    ...base,
    'TERM': 'xterm-256color',
    'COLORTERM': 'truecolor',
    if (!hasLocale) 'LANG': os == 'linux' ? 'C.UTF-8' : 'en_US.UTF-8',
  };
}

/// Paths as typed into the shell on [os] when files are dropped on a terminal (as the Mac's
/// Terminal does): each quoted when it needs it, separated and followed by a space, so the
/// next word can be typed at once. PowerShell quotes with `'…'` (a `'` doubled); the others
/// (zsh, bash, fish…) escape each character the shell would read with `\`.
String shellPaths(String os, List<String> paths) =>
    [for (final p in paths) os == 'windows' ? _powerShellQuote(p) : _posixQuote(p)].map((p) => '$p ').join();

/// Whether [path] can be typed at a prompt: a control character in a name would be a key pressed (Ctrl-C,
/// Return).
bool canTypePath(String path) => !path.contains(RegExp(r'[\x00-\x1f\x7f-\x9f]'));

String _posixQuote(String path) => path.replaceAllMapped(_posixSpecial, (m) => '\\${m[0]}');

/// What isn't plain in a word for a POSIX shell (`[A-Za-z0-9_./+,:@%=-]` and other scripts'
/// letters are).
final _posixSpecial = RegExp(r'''[\s'"\\$`!&*()\[\]{}|;<>?~#^]''');

String _powerShellQuote(String path) => RegExp(r'^[A-Za-z0-9_.:\\/-]+$').hasMatch(path)
    ? path
    : "'${path.replaceAllMapped(_powerShellQuotes, (m) => '${m[0]}${m[0]}')}'";

/// What PowerShell takes for a single quote, the curly ones too.
final _powerShellQuotes = RegExp('[\'\u2018\u2019\u201a\u201b]');

/// A Windows command line for [executable] and [arguments], quoted so that the program's C
/// runtime (`CommandLineToArgvW`) reads back exactly [arguments].
String windowsCommandLine(String executable, List<String> arguments) => [
  // The program's own name ends at the next quote, with no escapes.
  executable.contains(RegExp(r'[ \t]')) ? '"$executable"' : executable,
  for (final a in arguments) _quote(a),
].join(' ');

String _quote(String argument) {
  if (argument.isNotEmpty && !argument.contains(RegExp(r'[ \t\n\v"]'))) return argument;
  final out = StringBuffer('"');
  var slashes = 0;
  for (final c in argument.split('')) {
    if (c == r'\') {
      slashes++;
      continue;
    }
    // Backslashes count only before a quote: doubled there, and the quote escaped.
    out.write(r'\' * (c == '"' ? slashes * 2 + 1 : slashes));
    out.write(c);
    slashes = 0;
  }
  out.write(r'\' * (slashes * 2)); // before the closing quote
  out.write('"');
  return out.toString();
}

/// A Windows environment block: `name=value` each ended by a NUL, sorted by name without
/// regard to case (as `CreateProcess` asks), and a NUL more at the end.
String windowsEnvironmentBlock(Map<String, String> environment) {
  final names = environment.keys.toList()..sort((a, b) => a.toUpperCase().compareTo(b.toUpperCase()));
  final out = StringBuffer();
  for (final name in names) {
    out.write('$name=${environment[name]}\u0000');
  }
  if (names.isEmpty) out.write('\u0000');
  out.write('\u0000');
  return out.toString();
}

/// Windows' names are the same whatever their case (`Path`, `PATH`).
Map<String, String> _caseless(Map<String, String> environment) => {
  for (final MapEntry(:key, :value) in environment.entries) key.toUpperCase(): value,
};

String _join(String folder, String name) => folder.endsWith(r'\') ? '$folder$name' : '$folder\\$name';
