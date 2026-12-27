import 'dart:io' show Platform;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bootstrap/licenses.dart';
import 'bootstrap/note_duo_app.dart';
import 'platform/composing_keys.dart';
import 'platform/desktop_web_views.dart';
import 'services/services.dart';
import 'shell/mac_menu_bar.dart' show installTabletMenus;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux) installDesktopWebViews();
  if (Platform.isWindows) await placeWebViewData();
  if (Platform.isLinux) leaveComposingKeys();
  registerBundledLicenses(rootBundle);
  // The device's preferences (the theme) are read before the first frame, so a dark choice
  // doesn't open on a light frame. They never fail: unreadable ones are the defaults.
  final container = ProviderContainer();
  await container.read(devicePreferencesProvider.future);
  // Errors nothing caught go to the error log on this device (Settings › About).
  (await container.read(errorLogProvider.future)).install();
  installTabletMenus();
  runApp(UncontrolledProviderScope(container: container, child: const NoteDuoApp()));
}
