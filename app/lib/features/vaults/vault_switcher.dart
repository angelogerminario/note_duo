import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../git_ui/vault_mood.dart';
import '../../services/services.dart';
import 'remove_vault.dart';
import 'vault_chooser.dart';

/// Every vault the user added, in a panel: tap one to switch, its "…" menu takes it off the list
/// once asked (its files stay), "Add Vault…" shows the [VaultChooser] (the panel opens on it when [adding]).
/// [onOpened] runs after a switch or an add (the panel closes).
class VaultSwitcher extends ConsumerStatefulWidget {
  const VaultSwitcher({super.key, this.onOpened, this.adding = false});

  final VoidCallback? onOpened;
  final bool adding;

  @override
  ConsumerState<VaultSwitcher> createState() => _VaultSwitcherState();
}

class _VaultSwitcherState extends ConsumerState<VaultSwitcher> {
  String? _opening;
  String? _error;
  late var _adding = widget.adding;

  Future<void> _switch(VaultRecord record) async {
    setState(() {
      _opening = record.id;
      _error = null;
    });
    try {
      await ref.read(openVaultProvider.notifier).open(record);
      widget.onOpened?.call();
    } catch (e) {
      if (mounted) setState(() => _error = '“${record.name}”: ${describeVaultError(e)}');
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) => LightMorphPages(
    child: KeyedSubtree(key: ValueKey(_adding), child: _page(context)),
  );

  Widget _page(BuildContext context) {
    final gap = context.tokens.gap;
    if (_adding) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle('Add Vault', onBack: () => setState(() => _adding = false)),
          SizedBox(height: gap),
          VaultChooser(onDone: widget.onOpened),
        ],
      );
    }
    final vaults = ref.watch(vaultRegistryProvider).value?.vaults ?? const <VaultRecord>[];
    final openId = ref.watch(openVaultProvider).value?.record.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelTitle('Vaults'),
        SizedBox(height: gap),
        SettingsSection(
          children: [
            for (final record in vaults)
              _VaultRow(
                key: Key('vault-${record.id}'),
                record: record,
                state: record.id == openId
                    ? _RowState.open
                    : (record.id == _opening ? _RowState.opening : _RowState.closed),
                // The open vault: a tap just closes the panel.
                onPress: record.id == openId
                    ? widget.onOpened
                    : (_opening == null ? () => _switch(record) : null),
              ),
            _AddRow(key: const Key('vault-add'), onPress: () => setState(() => _adding = true)),
          ],
        ),
        if (_error case final error?) ...[
          SizedBox(height: gap * 1.5),
          ErrorAlert(title: 'The vault didn’t open', message: error),
        ],
      ],
    );
  }
}

enum _RowState { open, opening, closed }

/// How large a vault's picture is in its row.
double _picture(BuildContext context) => 32 * context.tokens.scaling;

/// One vault in the list: its picture, name and place (the open one's files too); a tick on the
/// open one, a spinner on the one opening, else a "…" menu that takes it off the list.
class _VaultRow extends ConsumerWidget with FTileMixin {
  const _VaultRow({super.key, required this.record, required this.state, required this.onPress});

  final VaultRecord record;
  final _RowState state;
  final VoidCallback? onPress;

  void _menu(BuildContext context, WidgetRef ref) => showMenuOverlay(
    context: context,
    menu: [
      FItemGroup(
        children: [
          MenuAction(
            icon: AppIcons.delete,
            title: 'Remove…',
            destructive: true,
            onPress: () => unawaited(_remove(context, ref)),
          ),
        ],
      ),
    ],
  );

  /// Asks first whether its files stay or go too.
  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final vaults = ref.read(openVaultProvider.notifier);
    final notices = Notices.of(context);
    final leave = await askRemoveVault(context, record);
    if (leave == null) return;
    try {
      if (!await vaults.forget(record, deleteFiles: leave == VaultLeave.deleteFiles)) {
        notices.say('Couldn’t confirm it’s you. The vault wasn’t removed.', icon: AppIcons.warning);
      }
    } on Object catch (e) {
      notices.say(e is VaultUnavailable ? e.message : describeFileError(e), icon: AppIcons.warning);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = state == _RowState.open;
    final mood = open ? ref.watch(vaultMoodProvider) : null;
    final contents = open ? ref.watch(vaultContentsProvider).value : null;
    final place = vaultPlaceShort(record, repository: ref.watch(vaultRepositoryProvider(record)).value);
    return FTile(
      prefix: ExcludeSemantics(
        child: VaultPicture(record, size: _picture(context), mood: mood?.cat ?? CatMood.calm),
      ),
      title: Text(record.name),
      subtitle: Text(
        [
          place,
          if (contents != null) contentsWords(contents.notes, contents.files),
          ?mood?.words,
        ].join(' · '),
        maxLines: 2,
      ),
      suffix: switch (state) {
        _RowState.open => Icon(
          FLucideIcons.check,
          semanticLabel: 'Open',
          color: context.theme.colors.primary,
        ),
        _RowState.opening => const FCircularProgress(size: .sm),
        _RowState.closed => Builder(
          builder: (anchor) => toolbarTip(
            'More for ${record.name}',
            FButton.icon(
              key: Key('vault-menu-${record.id}'),
              variant: .ghost,
              size: .sm,
              semanticsLabel: 'More for ${record.name}',
              onPress: () => _menu(anchor, ref),
              child: const Icon(AppIcons.more),
            ),
          ),
        ),
      },
      onPress: onPress,
    );
  }
}

/// Add Vault…, the list's last row, its + under the vaults' pictures.
class _AddRow extends StatelessWidget with FTileMixin {
  const _AddRow({super.key, required this.onPress});

  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FTile(
    prefix: SizedBox(width: _picture(context), child: const Icon(AppIcons.add)),
    title: const Text('Add Vault…'),
    onPress: onPress,
  );
}
