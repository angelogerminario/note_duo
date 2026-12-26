import 'dart:collection';
import 'dart:ui';

import 'package:flutter/widgets.dart';

/// What a laid out character depends on beside the view's own style. The whole
/// of it, not a hash: two cells whose hashes met drew each other's character.
typedef ParagraphKey = (int foreground, int background, int flags, int content);

/// A cache of laid out [Paragraph]s. This is used to avoid laying out the same
/// text multiple times, which is expensive.
class ParagraphCache {
  ParagraphCache(this._maximumSize);

  final int _maximumSize;

  final _cache = LinkedHashMap<ParagraphKey, Paragraph>();

  /// Returns a [Paragraph] for the given [key]. [key] is the same as the
  /// key argument to [performAndCacheLayout].
  Paragraph? getLayoutFromCache(ParagraphKey key) => _cache[key];

  /// Applies [style] and [textScaler] to [text] and lays it out to create
  /// a [Paragraph]. The [Paragraph] is cached and can be retrieved with the
  /// same [key] by calling [getLayoutFromCache].
  Paragraph performAndCacheLayout(
    String text,
    TextStyle style,
    TextScaler textScaler,
    ParagraphKey key,
  ) {
    final builder = ParagraphBuilder(style.getParagraphStyle());
    builder.pushStyle(style.getTextStyle(textScaler: textScaler));
    builder.addText(text);

    final paragraph = builder.build();
    paragraph.layout(ParagraphConstraints(width: double.infinity));

    // Full: the oldest goes (a screen uses a few hundred of them).
    if (_cache.length >= _maximumSize) _cache.remove(_cache.keys.first);
    _cache[key] = paragraph;
    return paragraph;
  }

  /// Clears the cache. This should be called when the same text and style
  /// pair no longer produces the same layout. For example, when a font is
  /// loaded.
  void clear() => _cache.clear();

  /// Returns the number of [Paragraph]s in the cache.
  int get length => _cache.length;
}
