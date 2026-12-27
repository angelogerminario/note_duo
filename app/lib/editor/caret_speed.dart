import '../design/design.dart' show Motion;
import '../services/device_preferences.dart';

/// How fast the caret glides to its next place (Settings › Editor). Reduce Motion goes before it: then
/// the caret is always there at once.
enum CaretSpeed {
  slow('Slow', 2.5),
  normal('Normal', 1),
  fast('Fast', 0.5),
  instant('Instant', 0);

  const CaretSpeed(this.label, this._times);
  final String label;
  final double _times;

  /// How long it takes; none: it doesn't glide.
  Duration get time => Motion.caret * _times;

  static const preference = Preference<CaretSpeed>('editor.caretSpeed', _saved, encode: Saved.name);

  static CaretSpeed _saved(Object? name) =>
      values.firstWhere((v) => v.name == Saved.text(name), orElse: () => normal);
}
