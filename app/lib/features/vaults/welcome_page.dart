import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'vault_chooser.dart';
import 'vault_color.dart';
import 'welcome_scene.dart';

/// A page before a vault shows: the picture ([WelcomeScene]) and [child], both in [color].
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.color, required this.eyes, required this.child});

  final VaultColor? color;
  final CatEyes eyes;
  final Widget child;

  @override
  Widget build(BuildContext context) => VaultTint(
    color: color,
    child: ScenePage(
      picture: WelcomeScene(eyes: eyes),
      child: child,
    ),
  );
}

/// First launch, no vault yet: the app's name, the question, the ways to a vault.
/// The first setup follows the vault made here ([FirstSetup.beginSetup]).
class FirstLaunch extends ConsumerStatefulWidget {
  const FirstLaunch({super.key});

  @override
  ConsumerState<FirstLaunch> createState() => _FirstLaunchState();
}

class _FirstLaunchState extends ConsumerState<FirstLaunch> {
  VaultColor? _color;

  @override
  void initState() {
    super.initState();
    ref.read(devicePreferencesProvider.notifier).beginSetup().ignore(); // a failure is reported
  }

  @override
  Widget build(BuildContext context) => WelcomePage(
    color: _color,
    eyes: _color == null ? CatEyes.open : CatEyes.happy,
    child: VaultChooser(
      onColor: (color) => setState(() => _color = color),
      lead: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.tokens.gap / 2,
        children: [
          Text('Note Duo', key: const Key('first-launch'), style: context.text.title),
          SizedBox(height: context.tokens.gap * 2),
        ],
      ),
    ),
  );
}

/// The vault just opened from a folder or a repository has no look of its own: its colour, then its
/// notes.
class VaultColorPage extends ConsumerStatefulWidget {
  const VaultColorPage({super.key, required this.vault});

  final VaultRecord vault;

  @override
  ConsumerState<VaultColorPage> createState() => _VaultColorPageState();
}

class _VaultColorPageState extends ConsumerState<VaultColorPage> {
  late VaultColor _color = suggestedVaultColor(ref);

  void _use() {
    ref.read(appearanceProvider.notifier).change((o) => withVaultColor(o, _color));
    ref.read(addedVaultProvider.notifier).set(null);
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    return WelcomePage(
      color: _color,
      eyes: CatEyes.happy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          Text(
            'Pick a color for “${widget.vault.name}”',
            key: const Key('vault-color-page'),
            style: context.text.title.copyWith(height: 1.25),
          ),
          VaultColorChoice(value: _color, onChanged: (color) => setState(() => _color = color)),
          FButton(key: const Key('vault-color-done'), onPress: _use, child: const Text('Open Vault')),
        ],
      ),
    );
  }
}
