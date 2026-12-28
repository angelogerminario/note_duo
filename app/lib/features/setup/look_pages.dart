import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';
import 'look_sample.dart';
import 'setup_page.dart';

/// The same on every page of the look, so it stays as they change.
const _sample = LookSample(key: Key('setup-look-sample'));

/// The first page: take the look as it is, or go through it. The rows say what it is.
class SimplePage extends ConsumerWidget {
  const SimplePage({super.key, required this.onSimple, required this.onCustomize});

  final VoidCallback? onSimple, onCustomize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    final theme = themeInUse(ref.watch(themeChoicesProvider), options.theme);
    return SetupPage(
      id: 'simple',
      picture: _sample,
      pictureShare: _pictureShare,
      title: 'Default Settings',
      detail: 'This is how Note Duo looks. You can change it later in Settings.',
      next: ('Choose Default Settings', onSimple),
      other: ('Customize', onCustomize),
      children: [
        SettingsSection(
          children: [
            SettingsValue(icon: FLucideIcons.palette, title: 'Theme', value: theme.name),
            SettingsValue(icon: FLucideIcons.sunMoon, title: 'Light or Dark', value: options.mode.label),
          ],
        ),
      ],
    );
  }
}

/// Light or dark, the theme, its accent.
class ThemePage extends ConsumerWidget {
  const ThemePage({super.key, required this.onBack, required this.onNext});

  final VoidCallback onBack, onNext;

  Future<void> _ownAccent(BuildContext context, WidgetRef ref) async {
    final picked = await pickColor(context, title: 'Accent', initial: context.theme.colors.primary);
    if (picked == null || !context.mounted) return;
    ref.read(appearanceProvider.notifier).change((o) => withAccent(o, AccentColor.custom, picked.toARGB32()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SetupPage(
    id: 'theme',
    picture: _sample,
    pictureShare: _pictureShare,
    title: 'Theme',
    onBack: onBack,
    next: ('Continue', onNext),
    children: [
      const ModeBar(),
      const ThemeGrid(shelf: true, plain: true),
      SettingsSection(children: [AccentRow(onOwn: () => unawaited(_ownAccent(context, ref)))]),
    ],
  );
}

/// Corners and contrast, then this device's sizes and haptics.
class DetailsPage extends StatelessWidget {
  const DetailsPage({super.key, required this.onBack, required this.onNext});

  final VoidCallback onBack;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => SetupPage(
    id: 'details',
    picture: _sample,
    pictureShare: _pictureShare,
    title: 'Details',
    onBack: onBack,
    next: ('Continue', onNext),
    children: const [
      SettingsSection(children: [CornersRow(), ContrastRow(compact: true)]),
      DeviceSection(compact: true),
    ],
  );
}

/// Less of a phone than a permission's page: there is more under it.
const _pictureShare = 0.35;
