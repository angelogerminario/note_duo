/// How the Windows and Linux apps update themselves (internal 2000): a feed signed with the key the
/// Mac's updates are signed with, the download checked against it, unpacked beside the app, and the
/// app's folder replaced once the app has closed (`bin/note_duo_update.dart`).
library;

export 'src/download.dart' show Downloader, redirectedTo;
export 'src/failure.dart';
export 'src/feed.dart';
export 'src/installed_app.dart';
export 'src/names.dart' show unsafeName;
export 'src/package_info.dart';
export 'src/release_tool.dart';
export 'src/replacing.dart';
export 'src/staging.dart';
export 'src/unpack.dart';
export 'src/updater.dart';
