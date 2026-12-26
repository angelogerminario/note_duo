import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/device_preferences.dart';

/// How wide a note's text column may grow (internal PARITY M39): wider windows get larger side margins, so
/// the column stays centered. A phone is never affected: its column is already narrower than the
/// smallest choice.
enum PageWidth {
  small(700, 'Small'),
  medium(900, 'Medium'),
  large(1200, 'Large');

  const PageWidth(this.maxWidth, this.label);

  /// The widest the text column gets.
  final double maxWidth;
  final String label;

  static PageWidth named(String? name) => values.firstWhere((w) => w.name == name, orElse: () => small);

  /// The one chosen on this device (Settings › App › Editor).
  static const preference = Preference<PageWidth>('note.pageWidth', _saved, encode: Saved.name);

  static PageWidth _saved(Object? name) => named(Saved.text(name));
}

/// The page width chosen on this device (Settings › App › Editor), kept in its preferences.
final pageWidthProvider = NotifierProvider<PageWidthChoice, PageWidth>(PageWidthChoice.new);

class PageWidthChoice extends Notifier<PageWidth> {
  @override
  PageWidth build() => ref.watch(PageWidth.preference.provider);

  void choose(PageWidth width) {
    state = width;
    ref.read(devicePreferencesProvider.notifier).set(PageWidth.preference, width).ignore();
  }
}
