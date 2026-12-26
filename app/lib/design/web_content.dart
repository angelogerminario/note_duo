import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/device_preferences.dart';

/// Whether a note's pictures from the web and a canvas's web pages load by themselves. Loading one tells
/// its server that, and from where, the note was opened.
enum WebContent {
  always('Always'),
  ask('Ask'),
  never('Never');

  const WebContent(this.label);

  final String label;

  static const preference = Preference<WebContent>('web.content', _saved, encode: Saved.name);

  static WebContent _saved(Object? name) => values.asNameMap()[Saved.text(name)] ?? always;
}

/// The addresses shown by hand while the choice is to ask, until the app closes.
final webShownProvider = NotifierProvider<WebShown, Set<String>>(WebShown.new);

class WebShown extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void show(String url) => state = {...state, url};
}

/// Whether an address's content loads now. Nothing does before the choice is read: a vault may open first.
final webLoadsProvider = Provider.autoDispose.family<bool, String>((ref, url) {
  final reading = ref.watch(devicePreferencesProvider.select((p) => p.isLoading && !p.hasValue));
  return !reading &&
      switch (ref.watch(WebContent.preference.provider)) {
        WebContent.always => true,
        WebContent.ask => ref.watch(webShownProvider.select((shown) => shown.contains(url))),
        WebContent.never => false,
      };
});
