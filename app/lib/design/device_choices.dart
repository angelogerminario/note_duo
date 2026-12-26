import '../services/device_preferences.dart';

// Choices kept on this device that more than one part of the app reads (internal 1263); a
// part's own choices are declared there.

/// The sidebar sections folded away (the app sidebar's `pinned`, `files`, `tags`; a calendar
/// side's `calendar-<id>`): their titles show, their rows don't. Empty: all open.
const foldedSectionsPreference = Preference<Set<String>>(
  'sidebar.folded',
  Saved.textSet,
  encode: Saved.sorted,
);

/// Colors picked by hand (`#RRGGBB`), the newest first: the pen's panel and a folder's look
/// offer them again (on this device, not in the vault).
const customColorsPreference = Preference<List<String>>('colors.custom', Saved.texts);

/// How many custom colors are kept: a row of the pen's panel.
const maxCustomColors = 8;

/// [colors] with [hex] first (moved there if it was in them) and without [replacing] (the
/// color it refines, picked a moment before), the oldest past [maxCustomColors] dropped.
List<String> withCustomColor(List<String> colors, String hex, {String? replacing}) {
  bool same(String a, String? b) => a.toUpperCase() == b?.toUpperCase();
  return [hex, ...colors.where((c) => !same(c, hex) && !same(c, replacing))].take(maxCustomColors).toList();
}

extension DeviceChoices on DevicePreferencesNotifier {
  /// Folds [section] away, or opens it.
  Future<void> toggleFold(String section) => change((p) {
    final folded = {...p.get(foldedSectionsPreference)};
    if (!folded.remove(section)) folded.add(section);
    return p.withValue(foldedSectionsPreference, folded);
  });

  /// Keeps [hex] first among the custom colors ([withCustomColor]).
  Future<void> rememberColor(String hex, {String? replacing}) => change(
    (p) => p.withValue(
      customColorsPreference,
      withCustomColor(p.get(customColorsPreference), hex, replacing: replacing),
    ),
  );
}
