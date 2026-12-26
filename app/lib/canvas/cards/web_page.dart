import 'dart:async';

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Whether web cards show their live page: wherever there is a web view (not in widget tests).
final webViewsProvider = Provider<bool>((ref) => WebViewPlatform.instance != null);

/// Whether a web card's [url] can be shown live: http and https only (a canvas from elsewhere
/// may hold `file:` or `javascript:` addresses).
bool isWebAddress(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;
}

/// A web card's live page (CANVAS.md §2), loaded while the card is near the view. On the board it
/// takes no touches (a drag across it moves the board); while the card is selected (live) the
/// editing layer shows it, and it takes them all: a link followed shows its page there ([WebNav]
/// goes back), the card's address stays the file's. Its key is the card's ([WebPageKey]), so it
/// moves there and back without loading again.
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.url, this.nav});

  final String url;

  /// Its history's buttons, in the card's strip.
  final WebNav? nav;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  final _web = WebViewController();

  @override
  void initState() {
    super.initState();
    unawaited(_web.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(
      _web.setNavigationDelegate(
        NavigationDelegate(
          onUrlChange: (_) => widget.nav?._refresh(),
          onPageFinished: (_) => widget.nav?._refresh(),
        ),
      ),
    );
    widget.nav?._web = _web;
    _load();
  }

  @override
  void didUpdateWidget(WebPage old) {
    super.didUpdateWidget(old);
    if (old.nav != widget.nav) {
      if (old.nav?._web == _web) old.nav?._web = null;
      widget.nav?._web = _web;
    }
    if (old.url != widget.url) _load();
  }

  @override
  void dispose() {
    if (widget.nav?._web == _web) widget.nav?._web = null;
    super.dispose();
  }

  void _load() {
    if (isWebAddress(widget.url)) unawaited(_web.loadRequest(Uri.parse(widget.url)));
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
    controller: _web,
    gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
  );
}

/// A web card's page history: [back] and [reload] for the strip's ← and ↻ while the card is
/// live, [canGoBack] once a link was followed.
class WebNav extends ChangeNotifier {
  WebViewController? _web;
  bool _canGoBack = false;

  bool get canGoBack => _canGoBack;

  void back() {
    if (_web case final web?) unawaited(web.goBack());
  }

  void reload() {
    if (_web case final web?) unawaited(web.reload());
  }

  Future<void> _refresh() async {
    final can = await _web?.canGoBack() ?? false;
    if (can == _canGoBack) return;
    _canGoBack = can;
    notifyListeners();
  }
}

/// A web card's page's key: the page keeps its place in the tree's eyes when it moves between
/// the board and the editing layer, and its history ([nav]) goes with it.
class WebPageKey extends GlobalObjectKey<State<WebPage>> {
  const WebPageKey(this.nav) : super(nav);

  final WebNav nav;
}

/// One key per web card of a board.
class WebPageKeys {
  final _keys = <String, WebPageKey>{};

  WebPageKey of(String card) => _keys.putIfAbsent(card, () => WebPageKey(WebNav()));
}
