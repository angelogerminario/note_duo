import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';
import '../shell/app_menus.dart';
import '../shell/mac_menu_bar.dart';

/// A page of the gate: its header (the app's name, Settings at its end), and [children] in a centred,
/// scrolling column; on the Mac, the menu bar with the app's menu.
class GatePage extends StatelessWidget {
  const GatePage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    return MacMenuBar(
      onSettings: () => openAppSettings(context),
      child: FScaffold(
        childPad: false,
        header: const BandHeader(title: 'Note Duo', suffixes: [SettingsButton()]),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(pad) + MediaQuery.paddingOf(context).copyWith(top: 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );
  }
}

/// Try Again: open the vault to open at launch once more.
class TryAgain extends ConsumerWidget {
  const TryAgain({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => FButton(
    variant: .outline,
    prefix: const Icon(AppIcons.sync),
    onPress: () => ref.invalidate(openVaultProvider),
    child: const Text('Try Again'),
  );
}
