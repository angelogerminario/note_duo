import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

// A site browsed inside the app with a bar of the app's own over it, which knows the page's
// address (GitHub's sign-in). `WebPages` (web_pages.dart) shows a page in the system's
// view instead: it tells the app nothing.

/// What a page of the app's browser is doing: its address (the site's own moves without a load
/// included), how far it has loaded (1: all of it), whether it has one to go back to, and
/// whether it couldn't be reached.
typedef BrowserState = ({Uri page, double progress, bool canGoBack, bool failed});

/// A site open in the app, until [dispose].
abstract interface class BrowserPage {
  ValueListenable<BrowserState> get state;

  /// The page itself, filling its place.
  Widget view();

  Future<void> back();
  Future<void> reload();
  void dispose();
}

/// Opens sites inside the app, where the platform has a web view.
abstract interface class InAppBrowser {
  /// Whether it can here; elsewhere the system's browser has to do.
  bool get supported;

  /// Opens [site]. Its pages are those [stays] says yes to; a link to any other opens in the
  /// system's browser.
  BrowserPage open(Uri site, {required bool Function(Uri) stays});
}

/// The platform's browser; tests override it.
final inAppBrowserProvider = Provider<InAppBrowser>((ref) => const WebViewBrowser());

/// [InAppBrowser] on webview_flutter (Windows and Linux: desktop_web_views.dart).
final class WebViewBrowser implements InAppBrowser {
  const WebViewBrowser();

  @override
  bool get supported => WebViewPlatform.instance != null;

  @override
  BrowserPage open(Uri site, {required bool Function(Uri) stays}) => _WebViewPage(site, stays);
}

final class _WebViewPage implements BrowserPage {
  _WebViewPage(this._site, this._stays)
    : _state = ValueNotifier((page: _site, progress: 0, canGoBack: false, failed: false)) {
    // No web view after all (Windows without its WebView2): said as a page that can't be reached.
    unawaited(_start().catchError((Object _) => _set(progress: 1, failed: true)));
  }

  final Uri _site;
  final bool Function(Uri) _stays;
  final ValueNotifier<BrowserState> _state;
  final _web = WebViewController();
  var _gone = false;

  static const _blank = 'about:blank';

  @override
  ValueListenable<BrowserState> get state => _state;

  Future<void> _start() async {
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: _asked,
        onUrlChange: (change) {
          if (Uri.tryParse(change.url ?? '') case final page? when page.hasAuthority) _set(page: page);
          unawaited(_lookBack());
        },
        onPageStarted: (_) => _set(progress: 0, failed: false),
        onProgress: (percent) => _set(progress: percent / 100),
        onPageFinished: (_) {
          _set(progress: 1);
          unawaited(_lookBack());
        },
        onWebResourceError: _problem,
      ),
    );
    if (!_gone) await _web.loadRequest(_site);
  }

  /// A link: the site's own loads here; another site's opens in the system's browser, https only.
  /// What a page shows inside itself (a frame) is its own business.
  NavigationDecision _asked(NavigationRequest request) {
    final to = Uri.tryParse(request.url);
    if (!request.isMainFrame || request.url == _blank) return NavigationDecision.navigate;
    if (to != null && to.isScheme('https') && _stays(to)) return NavigationDecision.navigate;
    if (to != null && to.isScheme('https')) {
      unawaited(launchUrl(to, mode: LaunchMode.externalApplication).catchError((Object _) => false));
    }
    return NavigationDecision.prevent;
  }

  void _problem(WebResourceError error) {
    if (error.isForMainFrame != true) return;
    if (error.errorType == WebResourceErrorType.webContentProcessTerminated) {
      unawaited(_web.reload());
      return;
    }
    // A load the app or the page dropped for another (WebKit): not a failure.
    if (_dropped.contains(error.errorCode)) return;
    _set(progress: 1, failed: true);
  }

  /// WebKit's "cancelled" and "frame load interrupted", WebView2's "operation canceled".
  static final _dropped = defaultTargetPlatform == TargetPlatform.windows ? const {14} : const {-999, 102};

  Future<void> _lookBack() async {
    try {
      final can = await _web.canGoBack();
      _set(canGoBack: can);
    } on Object {
      // the page is gone
    }
  }

  void _set({Uri? page, double? progress, bool? canGoBack, bool? failed}) {
    if (_gone) return;
    final now = _state.value;
    _state.value = (
      page: page ?? now.page,
      progress: progress ?? now.progress,
      canGoBack: canGoBack ?? now.canGoBack,
      failed: failed ?? now.failed,
    );
  }

  /// The page takes its touches at once: left to wait for the app's gestures, a page could stop
  /// answering for good on a Mac (internal 1310).
  @override
  Widget view() => WebViewWidget(controller: _web, gestureRecognizers: _eager);

  static final _eager = {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)};

  @override
  Future<void> back() => _web.goBack();

  /// The page again; the site from its start when nothing loaded at all.
  @override
  Future<void> reload() async {
    final failed = _state.value.failed;
    _set(progress: 0, failed: false);
    await (failed ? _web.loadRequest(_state.value.page) : _web.reload());
  }

  @override
  void dispose() {
    _gone = true;
    // Nothing plays or runs on behind a page that is gone.
    unawaited(_web.loadRequest(Uri.parse(_blank)).catchError((Object _) {}));
    _state.dispose();
  }
}
