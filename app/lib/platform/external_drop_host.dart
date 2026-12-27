import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'external_drop.dart';

/// What a drop at a point would do, in a few words ("Add 3 files to Travel"), or why it can't.
@immutable
final class DropHint {
  const DropHint(this.label) : accepts = true;
  const DropHint.refused(this.label) : accepts = false;

  final String label;
  final bool accepts;

  @override
  bool operator ==(Object other) => other is DropHint && other.label == label && other.accepts == accepts;

  @override
  int get hashCode => Object.hash(label, accepts);
}

/// A part of the screen that takes drops from other apps.
class ExternalDropRegion extends SingleChildRenderObjectWidget {
  const ExternalDropRegion({
    super.key,
    this.enabled = true,
    required this.hint,
    required this.onDrop,
    this.onOver,
    this.onLeave,
    super.child,
  });

  /// Off: drops pass to the region around it.
  final bool enabled;

  /// What a drop of this drag here would do; null: it passes to the region around it.
  final DropHint? Function(ExternalDrag drag) hint;

  /// The drop, at its global point (the window's coordinates).
  final void Function(ExternalDrop drop, Offset global) onDrop;

  /// A drag it takes moves over it (to show where it would land).
  final void Function(ExternalDrag drag, Offset global)? onOver;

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

/// Listens to `noteduo/drop` for the app (one, at its root) and gives each drag and drop to the
/// deepest [ExternalDropRegion] under its point that wants it (Flutter's own hit test: what's on
/// top wins).
class ExternalDropHost extends StatefulWidget {
  const ExternalDropHost({super.key, this.label, this.onTarget, this.onRefused, required this.child});

  /// Draws a hint for a drag at a global point, over the app.
  final Widget Function(BuildContext context, DropHint hint, Offset global)? label;

  /// The drag came over another place that takes it.
  final void Function(BuildContext context)? onTarget;

  /// Something was let go where it can't go, with the reason when the place gave one.
  final void Function(BuildContext context, DropHint? hint)? onRefused;

  final Widget child;

  static const channel = MethodChannel('noteduo/drop');

  @override
  State<ExternalDropHost> createState() => _ExternalDropHostState();
}

class _ExternalDropHostState extends State<ExternalDropHost> {
  /// The host that listens now. A new one starts before the old one goes when the app's root is
  /// built anew: the old one must not take the channel from it (internal 1979).
  static _ExternalDropHostState? _listening;

  _RenderDropRegion? _over;
  final _shown = ValueNotifier<({DropHint hint, Offset at})?>(null);

  /// The drops whose content is still on its way.
  final _coming = <Object, Completer<DropContent>>{};

  @override
  void initState() {
    super.initState();
    _listening = this;
    ExternalDropHost.channel.setMethodCallHandler(_handle);
  }

  @override
  void dispose() {
    if (_listening == this) {
      _listening = null;
      ExternalDropHost.channel.setMethodCallHandler(null);
    }
    for (final drop in _coming.values) {
      drop.complete(const DropContent());
    }
    _shown.dispose();
    super.dispose();
  }

  Future<bool?> _handle(MethodCall call) async {
    if (!mounted) return null;
    final args = call.arguments is Map ? call.arguments as Map<Object?, Object?> : const <Object?, Object?>{};
    final at = Offset((args['x'] as num? ?? 0).toDouble(), (args['y'] as num? ?? 0).toDouble());
    switch (call.method) {
      case 'over':
        final drag = ExternalDrag.fromChannel(args), found = _find(drag, at);
        _hover(found, drag, at);
        return found?.hint.accepts ?? false;
      case 'exit':
        _hover(null, null, at);
      case 'drop':
        _dropped(args, at);
      case 'content':
        final content = DropContent.fromChannel(args), drop = _coming.remove(args['id']);
        drop == null ? unawaited(content.discard()) : drop.complete(content);
    }
    return null;
  }

  void _dropped(Map<Object?, Object?> args, Offset at) {
    final id = args['id'];
    final now = id == null ? DropContent.fromChannel(args) : null;
    final drag = now == null
        ? ExternalDrag.fromChannel(args)
        : ExternalDrag(
            files: now.files.length,
            folders: now.folders.length,
            isText: now.text != null && now.files.isEmpty && now.folders.isEmpty,
          );
    final found = now != null && now.isEmpty ? null : _find(drag, at);
    _hover(null, null, at);
    if (now != null && now.isEmpty) return;
    if (found == null || !found.hint.accepts) {
      unawaited(now?.discard()); // what is still to come is discarded as it comes
      return widget.onRefused?.call(context, found?.hint);
    }
    final Future<DropContent> content;
    if (now == null) {
      content = (_coming[id!] = Completer()).future;
    } else {
      content = Future.value(now);
    }
    found.region.region.onDrop(ExternalDrop(drag, content), at);
  }

  ({_RenderDropRegion region, DropHint hint})? _find(ExternalDrag drag, Offset global) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, global, View.of(context).viewId);
    for (final entry in result.path) {
      if (entry.target case final _RenderDropRegion r when r.region.enabled) {
        if (r.region.hint(drag) case final hint?) return (region: r, hint: hint);
      }
    }
    return null;
  }

  void _hover(({_RenderDropRegion region, DropHint hint})? found, ExternalDrag? drag, Offset at) {
    final takes = found != null && found.hint.accepts ? found.region : null;
    if (_over != takes) {
      if (_over case final old? when old.attached) old.region.onLeave?.call();
      _over = takes;
    }
    if (takes != null) {
      if (_shown.value?.hint != found!.hint) widget.onTarget?.call(context);
      takes.region.onOver?.call(drag!, at);
    }
    _shown.value = found == null ? null : (hint: found.hint, at: at);
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    fit: StackFit.passthrough,
    children: [
      widget.child,
      if (widget.label case final label?)
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: _shown,
              builder: (context, shown, _) =>
                  shown == null ? const SizedBox.shrink() : label(context, shown.hint, shown.at),
            ),
          ),
        ),
    ],
  );
}
