import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../git_ui/git_setup.dart';
import '../../git_ui/git_setup_steps.dart' show SetupLead;
import '../../services/services.dart';
import 'vault_color.dart';
import 'vault_kinds.dart';

/// Where a new vault lives: a folder on this device, a folder picked in Files, or a git repository.
/// The first page has the ways to one ([VaultKinds]); a tap opens the kind's own page in its place
/// (a new vault's name and colour, or the [GitSetup]), and a folder in Files goes straight to the
/// picker. Makes, picks or clones the vault and opens it; [onDone] runs after it opened (a clone's,
/// after the setup's last step).
class VaultChooser extends ConsumerStatefulWidget {
  const VaultChooser({super.key, this.lead, this.onColor, this.onDone});

  /// Over the kinds, gone once one is picked.
  final Widget? lead;

  /// Told the colour picked for a new vault, and null once its page is left: a host with a picture of
  /// its own shows it there. Null: the page has the vault's picture itself.
  final ValueChanged<VaultColor?>? onColor;

  final VoidCallback? onDone;

  @override
  ConsumerState<VaultChooser> createState() => _VaultChooserState();
}

class _VaultChooserState extends ConsumerState<VaultChooser> with BusyState {
  /// A name no vault on the list has.
  late final TextEditingController _name;
  var _page = _Page.kinds;
  late VaultColor _color = suggestedVaultColor(ref);

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _freeName());
  }

  String _freeName() {
    final taken = {
      for (final v in ref.read(vaultRegistryProvider).value?.vaults ?? const <VaultRecord>[]) v.name,
    };
    if (!taken.contains('Vault')) return 'Vault';
    return Iterable.generate(taken.length + 1, (i) => 'Vault ${i + 2}').firstWhere((n) => !taken.contains(n));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() => _open((vaults) async {
    await vaults.createBuiltIn(
      _name.text,
      mockNotes: ref.read(generatedNotesProvider),
      look: newVaultLook(_color),
    );
    return true;
  });

  /// Runs [make], which opens a vault or says it was given up (the picker cancelled).
  Future<void> _open(Future<bool> Function(OpenVault vaults) make) => runBusy(() async {
    if (await make(ref.read(openVaultProvider.notifier))) widget.onDone?.call();
  }, describe: describeVaultError);

  void _show(_Page page) {
    setState(() {
      _page = page;
      problem = null;
    });
    widget.onColor?.call(page == _Page.builtIn ? _color : null);
  }

  void _pick(VaultColor color) {
    setState(() => _color = color);
    widget.onColor?.call(color);
  }

  void _backToKinds() => _show(_Page.kinds);

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap * 1.5;
    final canPick = ref.watch(vaultHostProvider).value?.canPickFolder ?? false;
    return LightMorphPages(
      child: switch (_page) {
        _Page.git => GitSetup(
          key: const ValueKey('setup'),
          mode: GitSetupMode.clone,
          onBack: _backToKinds,
          onDone: () => widget.onDone?.call(),
        ),
        _Page.builtIn => KeyedSubtree(
          key: const ValueKey('built-in'),
          child: widget.onColor == null
              ? VaultTint(
                  color: _color,
                  child: Builder(builder: (_) => _builtIn(gap)),
                )
              : _builtIn(gap),
        ),
        _Page.kinds => KeyedSubtree(key: const ValueKey('kinds'), child: _kinds(gap, canPick)),
      },
    );
  }

  Widget _kinds(double gap, bool canPick) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ?widget.lead,
      VaultKinds(
        canPick: canPick,
        opening: busy ? VaultKind.folder : null,
        onPick: (kind) => switch (kind) {
          VaultKind.builtIn => _show(_Page.builtIn),
          VaultKind.git => _show(_Page.git),
          VaultKind.folder => _open((vaults) => vaults.addFolder()),
        },
      ),
      ..._errorAlert(gap),
    ],
  );

  /// A new vault on this device: its picture, name, place and colour.
  Widget _builtIn(double gap) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SetupLead('New Vault', onBack: busy ? null : _backToKinds),
      SizedBox(height: gap),
      if (widget.onColor == null) ...[
        Center(
          child: VaultCat(
            key: const Key('vault-picture'),
            size: 84 * context.tokens.scaling,
            eyes: CatEyes.happy,
          ),
        ),
        SizedBox(height: gap * 1.5),
      ],
      FTextField(
        key: const Key('vault-name'),
        control: .managed(controller: _name),
        enabled: !busy,
        label: const Text('Name'),
        description: Text(appFolderPlace),
        hint: 'Vault',
        textInputAction: TextInputAction.done,
        onSubmit: (_) => busy ? null : _create(),
      ),
      SizedBox(height: gap * 1.5),
      VaultColorChoice(value: _color, onChanged: _pick),
      if (ref.watch(generatedNotesProvider)) ...[
        SizedBox(height: gap),
        Text(
          'Starts with the demo files (Settings › About).',
          key: const Key('vault-mock-notes-on'),
          style: context.text.mutedSm,
        ),
      ],
      SizedBox(height: gap * 1.5),
      FButton(
        key: const Key('vault-create'),
        onPress: busy ? null : _create,
        prefix: busy ? const ButtonSpinner() : null,
        child: const Text('Create Vault'),
      ),
      ..._errorAlert(gap),
    ],
  );

  List<Widget> _errorAlert(double gap) => [
    if (problem case final error?) ...[
      SizedBox(height: gap),
      ErrorAlert(title: 'The vault didn’t open', message: error),
    ],
  ];
}

/// The chooser's pages: the kinds, then the kind's own.
enum _Page { kinds, builtIn, git }
