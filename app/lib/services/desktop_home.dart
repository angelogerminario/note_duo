import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:vault/vault.dart' show withSlashes;

import 'app_directories.dart';

/// The app's folders on Windows and Linux (internal 1333): vaults in a "Note Duo" folder of the
/// user's Documents, where any program sees them; the app's own data where path_provider puts it
/// (`%APPDATA%`, `%LOCALAPPDATA%`; `~/.local/share`, `~/.cache`).
Future<AppDirectories> desktopHome() async {
  String? documents;
  try {
    documents = (await getApplicationDocumentsDirectory()).path;
  } on MissingPlatformDirectoryException {
    // A Linux without xdg-user-dirs.
  }
  return desktopDirectories(
    documents: documents,
    support: (await getApplicationSupportDirectory()).path,
    caches: (await getApplicationCacheDirectory()).path,
    environment: Platform.environment,
    windows: Platform.isWindows,
  );
}

/// [desktopHome] from what the system said; [documents] null: none is set.
AppDirectories desktopDirectories({
  required String? documents,
  required String support,
  required String caches,
  required Map<String, String> environment,
  required bool windows,
}) {
  String clean(String path) {
    final p = withSlashes(path, windows: windows);
    return p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;
  }

  final home = clean(environment[windows ? 'USERPROFILE' : 'HOME'] ?? '');
  final found = clean(documents ?? '');
  // Linux sets Documents to the home folder itself when there is none.
  final base = found.isEmpty || found == home ? '$home/Documents' : found;
  return AppDirectories(documents: '$base/Note Duo', support: clean(support), caches: clean(caches));
}
