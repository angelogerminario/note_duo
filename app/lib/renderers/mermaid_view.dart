import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import 'diagram_place.dart';
import 'diagram_sizes.dart';
import 'mermaid_look.dart';
import 'mermaid_renderer.dart';

/// A Mermaid diagram (internal PARITY M13): its picture centered and shrunk to fit. Until it is drawn, its
/// place is held as high as it was last time ([DiagramSizes]) and the picture fades in; one that
/// can't be drawn is a card that says so ([DiagramMistake]). [live]: drawn under its source while
/// it is edited (internal EDITOR §6): the last picture stays while the next one is drawn (no jump at
/// each key), a moment after the typing stops; one that can't be drawn shows the last picture
/// faint with Mermaid's message.
class MermaidView extends ConsumerStatefulWidget {
  const MermaidView({super.key, required this.source, required this.mono, this.live = false, this.onEdit});

  final String source;

  /// The source's look on a mistake's card.
  final TextStyle mono;
  final bool live;

  /// A mistake's way to its source; null: the note can't be changed.
  final VoidCallback? onEdit;

  /// How long a live diagram waits after a change before it is drawn again.
  static const settle = Duration(milliseconds: 300);

  @override
  ConsumerState<MermaidView> createState() => _MermaidViewState();
}

class _MermaidViewState extends ConsumerState<MermaidView> {
  MermaidImage? _image;
  String? _error;

  (String, MermaidLook, double)? _drawn;
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(MermaidView old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _update() {
    final look = MermaidLook.of(context);
    final scale = MediaQuery.devicePixelRatioOf(context);
    final wanted = (widget.source, look, scale);
    if (wanted == _drawn) return;
    final first = _drawn == null;
    _drawn = wanted;
    _wait?.cancel();
    final renderer = ref.read(mermaidRendererProvider);
    if (renderer.cached(widget.source, look: look, scale: scale) case final image?) {
      _image = image;
      _error = null;
      _remember(image);
      return;
    }
    if (!widget.live) {
      _image = null;
      _error = ref.read(diagramSizesProvider).mistake(widget.source);
    }
    Future<void> render() async {
      final source = widget.source;
      try {
        final image = await renderer.render(source, look: look, scale: scale);
        if (!mounted || _drawn != wanted) return;
        _remember(image);
        setState(() {
          _image = image;
          _error = null;
        });
      } on Object catch (e) {
        if (!mounted || _drawn != wanted) return;
        if (!widget.live) ref.read(diagramSizesProvider).failed(source, '$e');
        setState(() => _error = '$e');
      }
    }

    if (widget.live && !first) {
      _wait = Timer(MermaidView.settle, render);
    } else {
      unawaited(render());
    }
  }

  /// Not the pictures between two keys: those of notes as they are left.
  void _remember(MermaidImage image) {
    if (!widget.live) ref.read(diagramSizesProvider).drawn(widget.source, Size(image.width, image.height));
  }

  Widget _place(DiagramSizes sizes) => LayoutBuilder(
    builder: (context, room) =>
        DiagramPlace(source: widget.source, height: sizes.heightIn(widget.source, room.maxWidth)),
  );

  @override
  Widget build(BuildContext context) {
    final sizes = ref.watch(diagramSizesProvider);
    final error = _error;
    final image = _image;
    if (widget.live) {
      final held = image == null && error == null && sizes.of(widget.source) != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (held) _place(sizes),
          if (image != null) Opacity(opacity: error == null ? 1 : 0.35, child: _picture(image)),
          if (error != null) Text(error, style: context.text.mutedSm),
        ],
      );
    }
    if (image != null) return _picture(image);
    if (error == null) return _place(sizes);
    return DiagramMistake(source: widget.source, message: error, mono: widget.mono, onEdit: widget.onEdit);
  }

  Widget _picture(MermaidImage image) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Image.memory(image.png, scale: image.scale, width: image.width, height: image.height),
    ),
  );
}
