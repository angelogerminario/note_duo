import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'picture_bytes.dart';
import 'picture_ground.dart';
import 'zoomable_image.dart';

/// One picture to zoom, whole in [room] (GIFs and WebPs play), on a sheet when one can see through it;
/// or why it can't be shown. Zoomed in it fills the view. [onSize]: its width and height, once drawn; [onZoomed]: zoomed in or not.
class PictureView extends ConsumerStatefulWidget {
  const PictureView({
    super.key,
    required this.path,
    required this.room,
    this.onSize,
    this.onZoomed,
    this.onTap,
    this.zoom,
  });

  final VaultPath path;

  /// What the bars take of the view.
  final EdgeInsets room;
  final ValueChanged<Size>? onSize;
  final ValueChanged<bool>? onZoomed;
  final VoidCallback? onTap;

  /// Its page's zoom buttons, while it is the one shown.
  final ImageZoom? zoom;

  /// The most a small picture (an icon) grows to fill the view.
  static const maxGrowth = 2.0;

  @override
  ConsumerState<PictureView> createState() => _PictureViewState();
}

class _PictureViewState extends ConsumerState<PictureView> {
  /// Whether the picture couldn't be drawn.
  var _broken = false;
  ImageStream? _stream;
  Uint8List? _measured;
  Size? _size;
  late final _listener = ImageStreamListener((info, _) {
    final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
    if (!mounted || size == _size) return;
    setState(() => _size = size);
    widget.onSize?.call(size);
  }, onError: (_, _) => _break());

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _break() {
    if (_broken) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _broken = true);
    });
  }

  /// Its own size, told by its first frame.
  void _measure(Uint8List bytes) {
    if (identical(bytes, _measured)) return;
    _measured = bytes;
    _broken = false;
    _stream?.removeListener(_listener);
    _stream = CappedImage.memory(bytes).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  static double _fit(Size free, Size size) => math.min(free.width / size.width, free.height / size.height);

  Widget _cantShow(String message) => Padding(
    padding: widget.room,
    child: PageMessage(
      key: const Key('file-cant-show'),
      picture: const CatPicture(CatEyes.crossed),
      title: 'Can’t open this picture',
      message: message,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final path = widget.path, drawing = path.kind == VaultItemKind.drawing;
    final read = ref.watch(pictureBytesProvider(path));
    final bytes = read.value;
    if (bytes == null) {
      if (read.error case final error?) return _cantShow(describeFileError(error));
      return Padding(
        padding: widget.room,
        child: const Center(child: FCircularProgress(key: Key('file-loading'))),
      );
    }
    if (_broken) {
      return _cantShow(drawing ? 'The SVG couldn’t be drawn.' : 'The image data couldn’t be read.');
    }
    if (drawing) return _svg(bytes);
    _measure(bytes);
    final size = _size;
    return LayoutBuilder(
      builder: (context, box) {
        final free = widget.room.deflateSize(box.biggest);
        final grow = size == null || size.isEmpty ? 1.0 : math.min(_fit(free, size), PictureView.maxGrowth);
        widget.zoom?.fitted = grow;
        return ZoomableImage(
          label: path.name,
          room: widget.room,
          onZoomed: widget.onZoomed,
          onTap: widget.onTap,
          zoom: widget.zoom,
          child: _sheet(
            SizedBox(
              width: size == null ? null : size.width * grow,
              height: size == null ? null : size.height * grow,
              child: Image(
                image: CappedImage.memory(bytes),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) {
                  _break();
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
      },
    );
  }

  /// [child] with the sheet under it when one can see through it.
  Widget _sheet(Widget child) {
    final ground = ref.watch(pictureGroundProvider(widget.path));
    return DecoratedBox(
      key: const Key('picture-sheet'),
      decoration: BoxDecoration(color: ground.value),
      child: child,
    );
  }

  /// Grown to fit, whatever size it says.
  Widget _svg(Uint8List data) => ZoomableImage(
    label: widget.path.name,
    fill: true,
    room: widget.room,
    onZoomed: widget.onZoomed,
    onTap: widget.onTap,
    zoom: widget.zoom,
    child: _sheet(
      SvgPicture.memory(
        data,
        errorBuilder: (_, _, _) {
          _break();
          return const SizedBox.shrink();
        },
      ),
    ),
  );
}
