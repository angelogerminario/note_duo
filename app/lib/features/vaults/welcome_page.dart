import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'vault_chooser.dart';
import 'vault_color.dart';
import 'welcome_scene.dart';

/// A page before a vault shows: the picture ([WelcomeScene]) beside [child], over it where the window
/// is narrow, both in [color]. The picture makes way for a keyboard.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.color, required this.eyes, required this.child});

  final VaultColor? color;
  final CatEyes eyes;
  final Widget child;

  /// The column's width, and the least a picture is worth showing in.
  static const _column = 420.0, _leastPicture = 130.0;

  @override
  Widget build(BuildContext context) => VaultTint(
    color: color,
    child: Builder(
      builder: (context) => FScaffold(
        childPad: false,
        resizeToAvoidBottomInset: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final safe = MediaQuery.paddingOf(context);
            final keyboard = MediaQuery.viewInsetsOf(context).bottom;
            final height = box.maxHeight - keyboard;
            final beside = box.maxWidth >= 760 || (box.maxWidth >= 600 && box.maxWidth > box.maxHeight * 1.3);
            final pad = context.tokens.padding * 1.5;
            final top = beside ? TopBand.bottomOf(context) : pad;
            Widget words(double room) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                pad + (beside ? 0 : safe.left),
                top,
                // Under the picture there is no camera to stay clear of.
                pad + (beside ? safe.right : 0),
                pad + math.max(safe.bottom, keyboard),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: beside ? math.max(0, room - top * 2) : 0),
                child: Center(
                  heightFactor: beside ? null : 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _column),
                    child: child,
                  ),
                ),
              ),
            );
            if (beside) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: WelcomeScene(eyes: eyes)),
                  Expanded(child: words(height)),
                ],
              );
            }
            final picture = safe.top + math.min(height * 0.44 - safe.top, box.maxWidth * 0.85);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: context.motion(Motion.move),
                  curve: Motion.ease,
                  height: keyboard > 0 || picture - safe.top < _leastPicture
                      ? TopBand.bottomOf(context)
                      : picture,
                  child: keyboard > 0 ? const SizedBox() : WelcomeScene(eyes: eyes),
                ),
                Expanded(child: words(height - picture)),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// First launch, no vault yet: the app's name, the question, the ways to a vault.
class FirstLaunch extends StatefulWidget {
  const FirstLaunch({super.key});

  @override
  State<FirstLaunch> createState() => _FirstLaunchState();
}

class _FirstLaunchState extends State<FirstLaunch> {
  VaultColor? _color;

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
