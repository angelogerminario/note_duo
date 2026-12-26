import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/theme_choice.dart';
import '../services/vault_fonts.dart';
import '../services/vault_themes.dart';
import 'theme_values.dart';

// The themes to pick from, and picking one.

/// A theme to pick: its id and name, what a built-in one is like, its look whole, as it would be on
/// screen (its own accent, none of the user's changes), and what it sets itself.
typedef ThemeChoice = ({String id, String name, String about, ThemeDoc look, ThemeDoc own});

/// The themes there are, in [themeEntries]' order, each worked out once: again only when the
/// vault's themes or fonts change.
final themeChoicesProvider = Provider<List<ThemeChoice>>((ref) {
  final vault = ref.watch(vaultThemesProvider).value ?? const VaultThemes();
  final fonts = ref.watch(vaultFontsProvider).value ?? const <String>{};
  return [
    for (final (:id, :name, :about, :doc) in themeEntries(vault))
      (
        id: id,
        name: name,
        about: about,
        look: resolveTheme(ThemeOptions(theme: id), vault, fonts: fonts),
        own: doc,
      ),
  ];
});

/// The theme in use; the default for one that is gone.
ThemeChoice themeInUse(List<ThemeChoice> choices, String id) =>
    choices.where((c) => c.id == id).firstOrNull ?? choices.first;

/// Uses theme [id] ([name] for people) at once: the changes made on the one before stay with it, the
/// ones made on this one come back. A [notice] (its name) says so, with Undo.
void pickTheme(BuildContext context, WidgetRef ref, String id, {required String name, String? notice}) {
  if (id == ref.read(appearanceProvider).theme) return;
  changeLook(context, ref, notice ?? name, (o) => o.themed(id));
}

/// Changes the look at once; [notice] says what was done, with Undo. Undo takes back the theme and its changes, not the mode picked since.
void changeLook(
  BuildContext context,
  WidgetRef ref,
  String notice,
  ThemeOptions Function(ThemeOptions) change,
) {
  final appearance = ref.read(appearanceProvider.notifier);
  final before = ref.read(appearanceProvider);
  appearance.change(change);
  ref
      .read(_toastProvider)
      .show(
        () => Notices.of(
          context,
        ).undo(notice, key: const Key('theme-undo'), onUndo: () => appearance.change((_) => before)),
      );
}

final _toastProvider = Provider((ref) => _OneNotice());

/// The last notice over the page: another takes its place, so trying a few themes leaves one.
class _OneNotice {
  VoidCallback? _away;

  void show(VoidCallback Function() notice) {
    _away?.call();
    _away = notice();
  }
}
