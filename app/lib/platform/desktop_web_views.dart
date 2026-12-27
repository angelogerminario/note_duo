import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_all_windows/webview_all_windows.dart' show WindowsWebViewController;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:webview_platform_interface/webview_platform_interface.dart' as desktop;

// webview_flutter on Windows and Linux (internal 1337): it has no web view of its own there, and
// webview_all's plugins have one behind a copy of its interface. This hands the calls the app
// makes to them, so its web pages are one code everywhere.

/// WebView2 keeps its data in the app's Application Support folder. By itself it makes a folder beside the
/// program, inside what an update replaces. At launch on Windows, before the first web page.
Future<void> placeWebViewData() async {
  try {
    final support = await getApplicationSupportDirectory();
    await WindowsWebViewController.initializeEnvironment(userDataPath: '${support.path}\\WebView2');
  } on Object {
    // No WebView2 on this computer, for one: a page says so when it opens.
  }
}

/// Puts webview_all's plugin, where this system has one, behind webview_flutter. At launch.
void installDesktopWebViews() {
  if (WebViewPlatform.instance != null) return;
  if (desktop.WebViewPlatform.instance case final native?) {
    WebViewPlatform.instance = DesktopWebViewPlatform(native);
  }
}

final class DesktopWebViewPlatform extends WebViewPlatform {
  DesktopWebViewPlatform(this.native);

  final desktop.WebViewPlatform native;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _Controller(
        params,
        native.createPlatformWebViewController(const desktop.PlatformWebViewControllerCreationParams())
          ..setDownloadDelegate(_noDownloads).ignore(),
      );

  /// A page in a card saves no files: WebView2 would put them in Downloads without a question.
  static final _noDownloads = desktop.WebViewDownloadDelegate(
    onDownloadRequest: (_) => const desktop.WebViewDownloadDecision.cancel(),
  );

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _Navigation(
    params,
    native.createPlatformNavigationDelegate(const desktop.PlatformNavigationDelegateCreationParams()),
  );

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) =>
      _View(params, native);
}

final class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.native) : super.implementation();

  final desktop.PlatformWebViewController native;

  @override
  Future<void> loadFlutterAsset(String key) => native.loadFlutterAsset(key);

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) =>
      native.loadHtmlString(html, baseUrl: baseUrl);

  @override
  Future<void> loadRequest(LoadRequestParams params) => native.loadRequest(
    desktop.LoadRequestParams(
      uri: params.uri,
      method: desktop.LoadRequestMethod.values.byName(params.method.name),
      headers: params.headers,
      body: params.body,
    ),
  );

  @override
  Future<String?> currentUrl() => native.currentUrl();
  @override
  Future<String?> getTitle() => native.getTitle();
  @override
  Future<bool> canGoBack() => native.canGoBack();
  @override
  Future<bool> canGoForward() => native.canGoForward();
  @override
  Future<void> goBack() => native.goBack();
  @override
  Future<void> goForward() => native.goForward();
  @override
  Future<void> reload() => native.reload();

  @override
  Future<void> setPlatformNavigationDelegate(covariant _Navigation handler) =>
      native.setPlatformNavigationDelegate(handler.native);

  @override
  Future<void> runJavaScript(String javaScript) => native.runJavaScript(javaScript);
  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) =>
      native.runJavaScriptReturningResult(javaScript);

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) => native.addJavaScriptChannel(
    desktop.JavaScriptChannelParams(
      name: params.name,
      onMessageReceived: (m) => params.onMessageReceived(JavaScriptMessage(message: m.message)),
    ),
  );

  @override
  Future<void> removeJavaScriptChannel(String name) => native.removeJavaScriptChannel(name);

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) =>
      native.setJavaScriptMode(desktop.JavaScriptMode.values.byName(mode.name));
  @override
  Future<void> setBackgroundColor(Color color) => native.setBackgroundColor(color);
  @override
  Future<void> setUserAgent(String? userAgent) => native.setUserAgent(userAgent);
}

final class _Navigation extends PlatformNavigationDelegate {
  _Navigation(super.params, this.native) : super.implementation();

  final desktop.PlatformNavigationDelegate native;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback ask) => native.setOnNavigationRequest(
    (request) async => desktop.NavigationDecision.values.byName(
      (await ask(NavigationRequest(url: request.url, isMainFrame: request.isMainFrame))).name,
    ),
  );

  @override
  Future<void> setOnPageStarted(PageEventCallback started) => native.setOnPageStarted(started);
  @override
  Future<void> setOnPageFinished(PageEventCallback finished) => native.setOnPageFinished(finished);
  @override
  Future<void> setOnProgress(ProgressCallback progress) => native.setOnProgress(progress);
  @override
  Future<void> setOnUrlChange(UrlChangeCallback changed) =>
      native.setOnUrlChange((change) => changed(UrlChange(url: change.url)));

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback failed) => native.setOnWebResourceError(
    (e) => failed(
      WebResourceError(
        errorCode: e.errorCode,
        description: e.description,
        errorType: e.errorType == null ? null : WebResourceErrorType.values.asNameMap()[e.errorType!.name],
        isForMainFrame: e.isForMainFrame,
        url: e.url,
      ),
    ),
  );
}

final class _View extends PlatformWebViewWidget {
  _View(super.params, this._native) : super.implementation();

  final desktop.WebViewPlatform _native;

  /// Built once: the plugin keeps the page by it.
  late final desktop.PlatformWebViewWidget _view = _native.createPlatformWebViewWidget(
    desktop.PlatformWebViewWidgetCreationParams(
      key: params.key,
      controller: (params.controller as _Controller).native,
      layoutDirection: params.layoutDirection,
      gestureRecognizers: params.gestureRecognizers,
    ),
  );

  @override
  Widget build(BuildContext context) => _view.build(context);
}
