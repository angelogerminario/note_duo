import 'dart:ffi';

import 'package:terminal_pty/src/kernel32.dart';
import 'package:terminal_pty/terminal_pty.dart';
import 'package:test/test.dart';

void main() {
  group('defaultShell', () {
    test('Windows: PowerShell 7 when it is on PATH, whatever the case of its name', () {
      final shell = defaultShell(
        os: 'windows',
        environment: {'Path': r'C:\Windows\system32;C:\Program Files\PowerShell\7\'},
        exists: (p) => p == r'C:\Program Files\PowerShell\7\pwsh.exe',
      );
      expect(shell.executable, r'C:\Program Files\PowerShell\7\pwsh.exe');
      expect(shell.arguments, ['-NoLogo']);
    });

    test('Windows: PowerShell 7 in its usual folder when PATH lacks it', () {
      final shell = defaultShell(
        os: 'windows',
        environment: {'ProgramFiles': r'D:\Apps', 'PATH': r'C:\Windows'},
        exists: (p) => p == r'D:\Apps\PowerShell\7\pwsh.exe',
      );
      expect(shell.executable, r'D:\Apps\PowerShell\7\pwsh.exe');
    });

    test('Windows: else Windows PowerShell, in the system folder', () {
      final shell = defaultShell(
        os: 'windows',
        environment: {'SystemRoot': r'E:\Win', 'PATH': r'C:\Windows'},
        exists: (_) => false,
      );
      expect(shell.executable, r'E:\Win\System32\WindowsPowerShell\v1.0\powershell.exe');
      expect(shell.arguments, ['-NoLogo']);
    });

    test('macOS and Linux: the login shell, else SHELL, else the system\'s; always a login shell', () {
      bool all(String _) => true;
      final fish = defaultShell(
        os: 'macos',
        environment: {'SHELL': '/bin/bash'},
        exists: all,
        loginShell: '/opt/fish',
      );
      expect(fish.executable, '/opt/fish');
      expect(fish.arguments, ['-l']);
      expect(
        defaultShell(os: 'linux', environment: {'SHELL': '/bin/zsh'}, exists: all).executable,
        '/bin/zsh',
      );
      expect(defaultShell(os: 'macos', environment: const {}, exists: all).executable, '/bin/zsh');
      expect(defaultShell(os: 'linux', environment: const {}, exists: all).executable, '/bin/bash');
      // A shell that is gone (uninstalled) is passed over.
      expect(
        defaultShell(
          os: 'macos',
          environment: const {},
          exists: (p) => p != '/gone',
          loginShell: '/gone',
        ).executable,
        '/bin/zsh',
      );
    });
  });

  test('shellEnvironment: a terminal\'s names, a UTF-8 locale only where none is set; none on Windows', () {
    final env = shellEnvironment('macos', {'HOME': '/Users/a', 'TERM': 'dumb'})!;
    expect(env, {
      'HOME': '/Users/a',
      'TERM': 'xterm-256color',
      'COLORTERM': 'truecolor',
      'LANG': 'en_US.UTF-8',
    });
    expect(shellEnvironment('linux', {})!['LANG'], 'C.UTF-8');
    expect(shellEnvironment('linux', {'LC_ALL': 'de_DE.UTF-8'})!.containsKey('LANG'), isFalse);
    expect(shellEnvironment('windows', {'PATH': 'x'}), isNull);
  });

  test('a dropped name with a control character is not typed; PowerShell’s curly quotes are doubled', () {
    for (final name in ['a\x03b', 'a\nb', 'a\x1b', 'a\u009b']) {
      expect(canTypePath(name), isFalse, reason: name.codeUnits.toString());
    }
    expect(canTypePath('/a/Größe 1 ’x’.md'), isTrue);
    expect(shellPaths('windows', ['a’;calc;‘.txt']), "'a’’;calc;‘‘.txt' ");
  });

  test('windowsCommandLine quotes as the C runtime reads back', () {
    expect(windowsCommandLine('pwsh.exe', ['-NoLogo']), 'pwsh.exe -NoLogo');
    expect(
      windowsCommandLine(r'C:\Program Files\PowerShell\7\pwsh.exe', ['-Command', 'echo "hi there"']),
      r'"C:\Program Files\PowerShell\7\pwsh.exe" -Command "echo \"hi there\""',
    );
    expect(windowsCommandLine('a.exe', ['']), 'a.exe ""');
    // Backslashes double only before a quote, the closing one included.
    expect(windowsCommandLine('a.exe', [r'C:\My Folder\']), r'a.exe "C:\My Folder\\"');
    expect(windowsCommandLine('a.exe', [r'C:\x\y']), r'a.exe C:\x\y');
    expect(windowsCommandLine('a.exe', [r'say \"x\" now']), r'a.exe "say \\\"x\\\" now"');
  });

  test(
    'windowsEnvironmentBlock: sorted without regard to case, each ended by a NUL, one more at the end',
    () {
      expect(
        windowsEnvironmentBlock({'b': '2', 'A': '1', 'Path': r'C:\'}),
        'A=1\u0000b=2\u0000Path=C:\\\u0000\u0000',
      );
      expect(windowsEnvironmentBlock(const {}), '\u0000\u0000');
    },
  );

  test('the Windows structures have their C sizes (64-bit)', () {
    expect(sizeOf<IntPtr>(), 8, reason: 'the sizes below are 64-bit Windows\'');
    expect(sizeOf<Coord>(), 4);
    expect(sizeOf<StartupInfo>(), 104);
    expect(sizeOf<StartupInfoEx>(), 112);
    expect(sizeOf<ProcessInformation>(), 24);
  });

  test('dropped paths are typed quoted, each followed by a space', () {
    expect(shellPaths('macos', ['/Users/me/Pictures/cat.png']), '/Users/me/Pictures/cat.png ');
    expect(
      shellPaths('macos', ['/Users/me/My Photos/it\'s (1).jpg', '/tmp/a&b']),
      r"/Users/me/My\ Photos/it\'s\ \(1\).jpg /tmp/a\&b ",
    );
    expect(shellPaths('linux', [r'/home/me/$HOME*.txt']), r'/home/me/\$HOME\*.txt ');
    expect(shellPaths('macos', ['/Users/me/Café-été_1+2.md']), '/Users/me/Café-été_1+2.md ');
    expect(shellPaths('windows', [r'C:\Users\me\cat.png']), r'C:\Users\me\cat.png ');
    expect(shellPaths('windows', [r"C:\Users\me\My Photos\it's.png"]), r"'C:\Users\me\My Photos\it''s.png' ");
    expect(shellPaths('macos', []), '');
  });
}
