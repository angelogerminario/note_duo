import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

// GitHub's sign-in page inside the app (internal 1171): iOS shows it in Safari's view over the
// app (SFSafariViewController), Android in a Custom Tab; computers open the system's browser
// (url_launcher has no view of its own there).

/// A web page the app opens while it waits on it.
abstract interface class WebPages {
  /// Opens [page] inside the app where the platform can, else in the system's browser.
  /// Whether it opened.
  Future<bool> open(Uri page);

  /// Closes the page [open] showed inside the app, where the app may (iOS); elsewhere the user
  /// closes it. Nothing open: nothing happens.
  Future<void> close();
}

/// The platform's pages; tests override it.
final webPagesProvider = Provider<WebPages>((ref) => LauncherWebPages());

/// [WebPages] through url_launcher.
final class LauncherWebPages implements WebPages {
  var _inApp = false;

  @override
  Future<bool> open(Uri page) async {
    _inApp = await supportsLaunchMode(LaunchMode.inAppBrowserView);
    return launchUrl(page, mode: _inApp ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication);
  }

  @override
  Future<void> close() async {
    if (!_inApp) return;
    _inApp = false;
    if (await supportsCloseForLaunchMode(LaunchMode.inAppBrowserView)) await closeInAppWebView();
  }
}
