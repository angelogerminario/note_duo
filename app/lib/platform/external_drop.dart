import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pasteboard.dart';

// Drops from other apps (Files, Photos, Safari, Finder), which Flutter doesn't receive: a
// native drop view (ios/Runner/ExternalDrop.swift, the Mac's MainFlutterWindow) sends their
// point and content on `noteduo/drop`, and [ExternalDropHost] hands each to the deepest
// enabled [ExternalDropRegion] under that point (Flutter's own hit test: what's on top wins).

/// What a drop from another app carries: its files (images, PDFs…), else its text.
final class ExternalDrop {
  ExternalDrop({List<PastedFile> files = const [], this.text, this.paths = const []})
    : hasFiles = files.isNotEmpty,
      _read = (() async => files);

  /// A drop's `files` as the native view sends them: a file from the Mac's Finder comes as its
  /// path, read only when [readFiles] asks (a drop on the terminal only types [paths]).
  ExternalDrop.fromChannel(List<Map<Object?, Object?>> files, {this.text, this.paths = const []})
    : hasFiles = files.isNotEmpty,
      _read = (() async => [for (final f in files) ?await _readOne(f)]);

  /// Whether the drop carries files (some may turn out unreadable: [readFiles] leaves them out).
  final bool hasFiles;

  final Future<List<PastedFile>> Function() _read;
  late final Future<List<PastedFile>> _files = _read();

  /// The files, read the first time they are asked for: a file from Finder with asynchronous
  /// reads, so a big one doesn't hold up the UI; one gone or unreadable is left out.
  Future<List<PastedFile>> readFiles() => _files;

  final String? text;

  /// Where the dropped files and folders are on this computer (a drop from Finder); empty when
  /// they come as data (Photos, a browser's image, iOS).
  final List<String> paths;

  static Future<PastedFile?> _readOne(Map<Object?, Object?> f) async {
    if (f['bytes'] != null) return PastedFile.fromChannel(f);
    try {
      return PastedFile.fromChannel({...f, 'bytes': await File(f['path']! as String).readAsBytes()});
    } on FileSystemException {
      return null; // gone, or not readable
    }
  }
}

/// A part of the screen that takes drops from other apps.
class ExternalDropRegion extends SingleChildRenderObjectWidget {
  const ExternalDropRegion({
    super.key,
    this.enabled = true,
    required this.onDrop,
    this.onOver,
    this.onLeave,
    super.child,
  });

  /// Off: drops pass to the region around it.
  final bool enabled;

  /// The drop, at its global point (the window's coordinates).
  final void Function(ExternalDrop drop, Offset global) onDrop;

  /// A drag from another app moves over it (to highlight where it would land).
  final void Function(Offset global)? onOver;

  /// The drag left it, ended, or dropped.
  final VoidCallback? onLeave;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderDropRegion(this);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderDropRegion).region = this;
}

class _RenderDropRegion extends RenderProxyBoxWithHitTestBehavior {
  _RenderDropRegion(this.region) : super(behavior: HitTestBehavior.translucent);

  ExternalDropRegion region;
}

/// Listens to `noteduo/drop` for the app (one, at its root).
class ExternalDropHost extends StatefulWidget {
  const ExternalDropHost({super.key, required this.child});

  final Widget child;

  static const channel = MethodChannel('noteduo/drop');

  @override
  State<ExternalDropHost> createState() => _ExternalDropHostState();
}

class _ExternalDropHostState extends State<ExternalDropHost> {
  _RenderDropRegion? _over;

  @override
  void initState() {
    super.initState();
    ExternalDropHost.channel.setMethodCallHandler(_handle);
  }

  @override
  void dispose() {
    ExternalDropHost.channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _handle(MethodCall call) async {
    if (!mounted) return;
    final args = call.arguments is Map ? call.arguments as Map<Object?, Object?> : const <Object?, Object?>{};
    final at = Offset((args['x'] as num? ?? 0).toDouble(), (args['y'] as num? ?? 0).toDouble());
    switch (call.method) {
      case 'over':
        _hover(_regionAt(at), at);
      case 'exit':
        _hover(null, at);
      case 'drop':
        final region = _regionAt(at);
        _hover(null, at);
        final files = [
          for (final f in args['files'] as List<Object?>? ?? const []) f! as Map<Object?, Object?>,
        ];
        final paths = [for (final p in args['paths'] as List<Object?>? ?? const []) p! as String];
        final text = args['text'] as String?;
        if (files.isEmpty && paths.isEmpty && (text == null || text.isEmpty)) return;
        region?.region.onDrop(ExternalDrop.fromChannel(files, text: text, paths: paths), at);
    }
  }

  _RenderDropRegion? _regionAt(Offset global) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, global, View.of(context).viewId);
    for (final entry in result.path) {
      if (entry.target case final _RenderDropRegion r when r.region.enabled) return r;
    }
    return null;
  }

  void _hover(_RenderDropRegion? region, Offset at) {
    if (_over != region) {
      if (_over case final old? when old.attached) old.region.onLeave?.call();
      _over = region;
    }
    region?.region.onOver?.call(at);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
