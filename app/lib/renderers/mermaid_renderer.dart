import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'mermaid_look.dart';

/// A Mermaid diagram as a PNG of [width]×[height] points at [scale] pixels per point.
class MermaidImage {
  const MermaidImage(this.png, this.width, this.height, this.scale);

  final Uint8List png;
  final double width, height, scale;
}

/// Why a diagram can't be drawn: Mermaid's parse error, or the engine failing.
class MermaidError implements Exception {
  const MermaidError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Draws Mermaid diagrams (internal PARITY M13).
abstract interface class MermaidRenderer {
  /// The diagram in [look]'s colours if it was drawn already: shown at once, without a frame of source.
  MermaidImage? cached(String source, {required MermaidLook look, required double scale});

  /// Draws [source] in [look]'s colours; throws [MermaidError].
  Future<MermaidImage> render(String source, {required MermaidLook look, required double scale});
}

/// One renderer for the app, its web view made on the first diagram.
final mermaidRendererProvider = Provider<MermaidRenderer>((ref) => WebMermaidRenderer());

/// Draws diagrams in one offscreen web view with the bundled mermaid.min.js (offline), one at a
/// time, as PNGs cached by source, colours and scale; the host page is `assets/mermaid`, results
/// posted back through a channel.
class WebMermaidRenderer implements MermaidRenderer {
  static const _page = 'assets/mermaid/mermaid-host.html';
  static const _cacheSize = 64;

  final _cache = <(String, MermaidLook, int), MermaidImage>{}; // insertion-ordered: the oldest goes first
  final _inFlight = <(String, MermaidLook, int), Future<MermaidImage>>{};

  /// Diagrams that never got done: not tried again, each try would keep the others waiting.
  final _endless = <String>{};
  final _pending = <int, Completer<Map<String, Object?>>>{};
  Future<WebViewController>? _engine;
  Future<void> _tail = Future.value();
  var _next = 0;

  static (String, MermaidLook, int) _key(String source, MermaidLook look, double scale) =>
      (source.trim(), look, scale.ceil().clamp(1, 3));

  @override
  MermaidImage? cached(String source, {required MermaidLook look, required double scale}) =>
      _cache[_key(source, look, scale)];

  @override
  Future<MermaidImage> render(String source, {required MermaidLook look, required double scale}) {
    final key = _key(source, look, scale);
    if (_cache[key] case final hit?) return Future.value(hit);
    if (key.$1.isEmpty) return Future.error(const MermaidError('The diagram is empty.'));
    if (_endless.contains(key.$1)) return Future.error(_tooLong);
    // A block body: `remove` returns this very future, and whenComplete would wait on it.
    return _inFlight[key] ??= _queued(key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  /// Diagrams draw one after another: Mermaid keeps global state while it renders.
  Future<MermaidImage> _queued((String, MermaidLook, int) key) {
    final result = _tail.then((_) => _draw(key));
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<MermaidImage> _draw((String, MermaidLook, int) key) async {
    final WebViewController web;
    try {
      web = await (_engine ??= _load());
    } on Object catch (e) {
      _engine = null;
      if (e is MermaidError) rethrow;
      throw MermaidError(
        // Windows 11 has it; a Windows 10 long without updates may not.
        defaultTargetPlatform == TargetPlatform.windows && e is PlatformException
            ? 'Diagrams need Microsoft Edge WebView2.'
            : 'Diagram engine unavailable: $e',
      );
    }
    final id = _next++;
    final done = Completer<Map<String, Object?>>();
    _pending[id] = done;
    final (source, look, scale) = key;
    await web.runJavaScript('window.noteDuoRun($id, ${jsonEncode(source)}, ${look.config}, 0, $scale)');
    final Map<String, Object?> r;
    try {
      r = await done.future.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      _pending.remove(id);
      _engine = null; // a stuck page: the next diagram loads a new one
      _endless.add(source);
      // The old one stops working.
      web.loadHtmlString('').ignore();
      throw _tooLong;
    }
    if (r['ok'] != true) throw MermaidError(_clean(r['message'] as String?));
    final image = MermaidImage(
      base64Decode(r['png']! as String),
      (r['width']! as num).toDouble(),
      (r['height']! as num).toDouble(),
      (r['scale']! as num).toDouble(),
    );
    _cache[key] = image;
    if (_cache.length > _cacheSize) _cache.remove(_cache.keys.first);
    return image;
  }

  static const _tooLong = MermaidError('The diagram took too long to draw.');

  Future<WebViewController> _load() async {
    final loaded = Completer<void>();
    final web = WebViewController();
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.setBackgroundColor(const Color(0x00000000));
    await web.addJavaScriptChannel('NoteDuo', onMessageReceived: _received);
    await web.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) => loaded.isCompleted ? null : loaded.complete(),
        onWebResourceError: (e) =>
            loaded.isCompleted ? null : loaded.completeError(MermaidError(e.description)),
        // Offline: once loaded, the page never leaves its folder (which Windows serves under an
        // address of its own, so the first load is taken as it is).
        onNavigationRequest: (r) =>
            !loaded.isCompleted || r.url.startsWith('file:') || r.url.startsWith('about:')
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ),
    );
    await web.loadFlutterAsset(_page);
    await loaded.future.timeout(const Duration(seconds: 20));
    final ready = await web.runJavaScriptReturningResult('window.noteDuoMermaidReady === true');
    if (!{'true', '1'}.contains('$ready')) throw const MermaidError('mermaid.min.js failed to load.');
    return web;
  }

  void _received(JavaScriptMessage message) {
    final Object? data;
    try {
      data = jsonDecode(message.message);
    } on FormatException {
      return; // not from our page's script
    }
    if (data is Map<String, Object?>) _pending.remove(data['id'])?.complete(data);
  }

  /// Mermaid's message without its stack and "Parse error on line…" noise kept short.
  static String _clean(String? message) {
    final text = (message ?? 'The diagram could not be drawn.').trim();
    final lines = text.split('\n');
    return lines.length > 4 ? lines.take(4).join('\n') : text;
  }
}
