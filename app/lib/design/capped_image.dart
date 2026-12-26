import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// [source] decoded at a size the memory has room for. A file of a few kilobytes may say it is 60,000
/// pixels a side, which whole is 14 GB: past [most] pixels it is drawn smaller, past [tooMany] it is
/// refused (its error builder shows), as a decoder needs all of them before it can make a picture smaller.
/// Only a JPEG is read small straight away, and phones do take them that large.
///
/// [width] and [height] (pixels) are the most it is needed at, as `cacheWidth` is; it is never made larger.
@immutable
class CappedImage extends ImageProvider<CappedImageKey> {
  const CappedImage(this.source, {this.width, this.height, this.jpeg = false});

  CappedImage.memory(Uint8List bytes, {int? width, int? height})
    : this(MemoryImage(bytes), width: width, height: height, jpeg: isJpeg(bytes));

  final ImageProvider<Object> source;
  final int? width, height;
  final bool jpeg;

  /// 50 megapixels, 200 MB: a phone's largest usual photo whole.
  static const most = 50000000;
  static const tooMany = 120000000;

  static bool isJpeg(Uint8List bytes) => bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;

  /// The size a picture of [w] × [h] pixels is decoded at. Throws a [FormatException] for one of too many.
  static ui.TargetImageSize sizeFor(int w, int h, {int? width, int? height, bool jpeg = false}) {
    if (w > tooMany ~/ math.max(1, h) && !jpeg) {
      throw FormatException('A picture of $w × $h pixels is too large');
    }
    var scale = math.min(1.0, math.sqrt(most / w / math.max(1, h)));
    if (width != null) scale = math.min(scale, width / w);
    if (height != null) scale = math.min(scale, height / h);
    if (scale >= 1) return ui.TargetImageSize(width: w, height: h);
    return ui.TargetImageSize(
      width: math.max(1, (w * scale).floor()),
      height: math.max(1, (h * scale).floor()),
    );
  }

  /// [bytes] decoded as [CappedImage.memory] does, for reading its pixels.
  static Future<ui.Codec> codec(Uint8List bytes, {int? width}) async => ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (w, h) => sizeFor(w, h, width: width, jpeg: isJpeg(bytes)),
  );

  @override
  Future<CappedImageKey> obtainKey(ImageConfiguration configuration) =>
      source.obtainKey(configuration).then((key) => CappedImageKey(key, width, height));

  @override
  ImageStreamCompleter loadImage(CappedImageKey key, ImageDecoderCallback decode) => source.loadImage(
    key.source,
    (buffer, {getTargetSize}) => decode(
      buffer,
      getTargetSize: (w, h) => sizeFor(w, h, width: width, height: height, jpeg: jpeg),
    ),
  );

  @override
  bool operator ==(Object other) =>
      other is CappedImage && other.source == source && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(source, width, height);
}

/// What Flutter's image cache keeps a [CappedImage] under.
@immutable
class CappedImageKey {
  const CappedImageKey(this.source, this.width, this.height);

  final Object source;
  final int? width, height;

  @override
  bool operator ==(Object other) =>
      other is CappedImageKey && other.source == source && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(source, width, height);
}
