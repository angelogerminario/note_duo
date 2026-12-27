// Puts a new version in the app's place once the app has closed. The app starts a copy of this
// program in the folder it made ready (Staging); Windows starts it again at the next sign-in with
// `--recover` when the computer stopped in the middle. Windows' setup runs it with `--remove <folder>`
// before it puts a version in, and when the app is uninstalled.
import 'dart:io';

import 'package:self_update/self_update.dart';

Future<void> main(List<String> args) async {
  if (args case ['--remove', final folder]) {
    final info = PackageInfo.of(folder);
    if (info != null) {
      final app = InstalledApp(folder, info);
      Staging.beside(app).clear();
      app.remove();
    }
    exit(0);
  }
  final staging = Staging(File(Platform.resolvedExecutable).parent.path);
  if (args.contains('--recover')) {
    final plan = ReplacePlan.read(staging);
    if (plan != null) recover(plan.folder, staging);
    exit(0);
  }
  await runHelper(staging, fromApp: stdin, open: _open, atNextSignIn: _atNextSignIn);
  exit(0);
}

Future<void> _open(String program, String folder) => Process.start(
  program,
  const [],
  // Not the app's own folder: Windows couldn't move it while a program is in it.
  workingDirectory:
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? File(folder).parent.path,
  mode: ProcessStartMode.detached,
);

/// Windows' RunOnce: what it names runs once when this user signs in.
Future<void> _atNextSignIn({required bool on}) async {
  const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce', name = 'NoteDuoUpdate';
  final reg = '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\reg.exe';
  try {
    await Process.run(reg, [
      if (on) ...[
        'add', key, '/v', name, '/t', 'REG_SZ', '/d', '"${Platform.resolvedExecutable}" --recover', '/f', //
      ] else ...[
        'delete', key, '/v', name, '/f', //
      ],
    ]);
  } on ProcessException {
    // The swap goes on: it takes the two moves no time.
  }
}
