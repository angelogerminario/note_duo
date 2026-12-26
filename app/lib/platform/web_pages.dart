import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_views.dart' show openLink;

/// Opens a page the app sends someone to (GitHub's sign-in, a token's page) in the system's browser, where
/// they are signed in and have their passwords and passkeys (internal 1917). Whether it opened; tests
/// override it.
final webPagesProvider = Provider<Future<bool> Function(Uri page)>((ref) => openLink);
