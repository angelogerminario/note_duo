import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'desktop_home.dart';
import 'mac_home.dart';
import 'vault_registry.dart' show noRetry;

/// The app's own folders on this device. Nothing here is ever inside a vault.
///
/// - [documents]: built-in vaults (one folder each), visible in Files on iOS under
///   On My iPhone › the app's name (`iosAppName`).
/// - [support]: device state — the vault registry (`vaults.json`), later settings.
/// - [caches]: rebuildable data — one index database per vault (`indexes/<id>.sqlite`). The
///   system may purge it; the index is then rebuilt by the next scan.
final class AppDirectories {
  const AppDirectories({required this.documents, required this.support, required this.caches});

  /// The platform's folders (sandbox containers on iOS; on the Mac, without the App Sandbox,
  /// [settleMacHome]'s; on Windows and Linux [desktopHome]'s).
  static Future<AppDirectories> platform() async {
    if (Platform.isWindows || Platform.isLinux) return desktopHome();
    final support = (await getApplicationSupportDirectory()).path;
    final env = Platform.environment;
    if (Platform.isMacOS && !env.containsKey('APP_SANDBOX_CONTAINER_ID') && env['HOME'] != null) {
      return settleMacHome(
        home: env['HOME']!,
        // Unsandboxed, Application Support's folder is named after the bundle id.
        bundleId: support.split('/').last,
        onError: (e, stack) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: e,
            stack: stack,
            library: 'note_duo',
            context: ErrorDescription('while moving the vaults out of the old container'),
          ),
        ),
      );
    }
    return AppDirectories(
      documents: (await getApplicationDocumentsDirectory()).path,
      support: support,
      caches: (await getApplicationCacheDirectory()).path,
    );
  }

  /// Three folders under [root] (tests and the simulator's integration tests).
  factory AppDirectories.under(String root) =>
      AppDirectories(documents: '$root/Documents', support: '$root/Support', caches: '$root/Caches');

  final String documents, support, caches;

  /// Where vault [id]'s index lives.
  String indexPath(String id) => '$caches/indexes/$id.sqlite';

  /// Creates the folders that don't exist yet.
  Future<void> ensure() async {
    for (final path in [documents, support, '$caches/indexes']) {
      await Directory(path).create(recursive: true);
    }
  }
}

/// The app's folders; tests override it with [AppDirectories.under] a temporary folder.
final appDirectoriesProvider = FutureProvider<AppDirectories>((ref) async {
  final dirs = await AppDirectories.platform();
  await dirs.ensure();
  return dirs;
}, retry: noRetry);
