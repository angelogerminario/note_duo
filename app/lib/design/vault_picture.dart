import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/device_preferences.dart';
import '../services/open_vault.dart';
import '../services/vault_record.dart';
import 'cat.dart';
import 'mood_cat.dart';
import 'vault_accents.dart';
import 'vault_identicon.dart';

/// What a vault's picture is, picked in its settings.
enum VaultFace {
  /// The app's cat, which shows how the sync is.
  cat('Cat'),

  /// The pattern of its name ([VaultIdenticon]).
  pattern('Pattern');

  const VaultFace(this.label);

  final String label;
}

/// The vaults, by their id, drawn as their name's pattern on this device; the others are cats.
final vaultPatternsPreference = Preference<Set<String>>(
  'vault.patterns',
  Saved.textSet,
  encode: Saved.sorted,
);

/// A listed vault's picture in its own accent, whichever vault is open: the cat in its [mood], or its
/// name's pattern ([VaultFace]).
class VaultPicture extends ConsumerWidget {
  const VaultPicture(this.record, {super.key, required this.size, this.mood = CatMood.calm});

  final VaultRecord record;
  final double size;
  final CatMood mood;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openVaultProvider.select((s) => s.value?.record.id == record.id));
    final own = open ? null : ref.watch(vaultAccentProvider(record));
    final colors = context.theme.colors;
    final accent = colors.brightness == Brightness.dark ? own?.dark : own?.light;
    final pattern = ref.watch(vaultPatternsPreference.provider.select((ids) => ids.contains(record.id)));
    if (pattern) return VaultIdenticon(record.name, size: size, accent: accent);
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: MoodCat(size: size, color: accent ?? colors.primary, mood: mood),
      ),
    );
  }
}

/// A vault's cat in a square of [size]; in the theme's accent when it has no [color] of its own.
class VaultCat extends StatelessWidget {
  const VaultCat({super.key, required this.size, this.color, this.eyes = CatEyes.open});

  final double size;
  final Color? color;
  final CatEyes eyes;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Center(
      child: Cat(size: size, color: color ?? context.theme.colors.primary, eyes: eyes),
    ),
  );
}
