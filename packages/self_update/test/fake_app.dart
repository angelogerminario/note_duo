// The app of updater_test.dart, a program of its own: it writes its build to LOG, and as the old one
// updates itself from FEED and restarts (or only quits, with QUIT).
import 'dart:io';

import 'package:self_update/self_update.dart';

Future<void> main() async {
  final env = Platform.environment;
  final app = InstalledApp.of(Platform.resolvedExecutable)!;
  final log = File(env['LOG']!);
  log.writeAsStringSync('${app.info.build}\n', mode: FileMode.append);
  final updater = SelfUpdater(
    app: app,
    feed: Uri.parse(env['FEED']!),
    publicKey: env['KEY']!,
    memory: File('${log.path}.memory'),
    local: true,
    soon: const Duration(milliseconds: 500),
  )..start(automatic: false);
  if (app.info.build != env['OLD']) {
    // Long enough to clear what the update left.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    log.writeAsStringSync('tidied\n', mode: FileMode.append);
    exit(0);
  }
  updater.reports.listen((report) async {
    if (report.stage == UpdaterStage.failed) {
      log.writeAsStringSync('failed ${report.error}\n', mode: FileMode.append);
      exit(1);
    }
    if (report.stage != UpdaterStage.ready) return;
    if (env['QUIT'] == null) await updater.restart();
    log.writeAsStringSync('closed\n', mode: FileMode.append);
    exit(0);
  });
  await updater.install();
}
