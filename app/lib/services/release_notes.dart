import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_build.dart';
import 'release_text.dart';

/// Every version up to this one and what was new in it, the newest first
/// (`tool/release_notes.dart` writes it from `docs/releases/`).
final releaseNotesProvider = FutureProvider<List<Release>>(
  (ref) async => decodeReleases(await rootBundle.loadString('assets/release_notes.json', cache: false)),
);

/// This app's version, marked in the list; tests give their own.
final ownVersionProvider = Provider<String>((ref) => appVersion);
