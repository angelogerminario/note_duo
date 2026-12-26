import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'library_operations.dart';

/// Icon and Color… on a folder (internal 542–545): a panel with the folder as it will look, its
/// colours (Default, the named ones, ＋ any colour, then this device's custom ones, as the pen's
/// panel) and every Lucide icon, searchable. A pick applies at once; Reset puts back the plain
/// folder.
void showFolderLook(BuildContext context, WidgetRef ref, VaultPath folder) {
  final look = ref.read(folderLooksProvider).value?[folder] ?? FolderLook.none;
  openPanel<void>(
    context,
    title: 'Icon and Color',
    (panel) => FolderLookPanel(folder: folder, initial: look),
  );
}

class FolderLookPanel extends ConsumerStatefulWidget {
  const FolderLookPanel({super.key, required this.folder, required this.initial});

  final VaultPath folder;
  final FolderLook initial;

  @override
  ConsumerState<FolderLookPanel> createState() => _FolderLookPanelState();
}

class _FolderLookPanelState extends ConsumerState<FolderLookPanel> {
  late FolderLook _look = widget.initial;
  String _query = '';
  late List<String> _icons = searchIcons('');

  /// The colour pad is open, at this colour; the custom colour it last remembered.
  bool _picking = false;
  HSVColor _hsv = const HSVColor.fromAHSV(1, 210, 0.7, 0.9);
  String? _remembered;

  void _set(FolderLook look, {bool write = true}) {
    if (look == _look && !write) return;
    setState(() => _look = look);
    if (write) unawaited(runFileAction(context, ref, (a) => a.setFolderLook(widget.folder, look)));
  }

  bool _isColor(String? c) => _look.color?.toLowerCase() == c?.toLowerCase();

  void _search(String query) => setState(() {
    _query = query;
    _icons = searchIcons(query);
  });

  void _openPad() {
    final now = folderColor(_look, context.tokens.named);
    setState(() {
      if (now != null) _hsv = HSVColor.fromColor(now);
      _picking = !_picking;
    });
  }

  /// A move on the pad: shown at once, written when the finger lifts ([_padEnded]).
  void _padMoved(HSVColor hsv) {
    _hsv = hsv;
    _set(_look.withColor(hexOf(hsv.toColor())), write: false);
  }

  void _padEnded() {
    final hex = _look.color;
    if (hex == null) return;
    _set(_look);
    final replacing = _remembered;
    _remembered = hex;
    unawaited(ref.read(devicePreferencesProvider.notifier).rememberColor(hex, replacing: replacing));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = ShellMetrics.isCompact(size.width);
    final pad = context.tokens.padding, gap = context.tokens.gap;
    return SizedBox(
      key: const Key('folder-look'),
      width: compact ? null : 420,
      height: compact ? size.height * 0.75 : (size.height * 0.75).clamp(360, 600),
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, gap, pad, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _preview(context),
            SizedBox(height: gap * 1.5),
            Text('Color', style: context.text.mutedSm),
            SizedBox(height: gap / 2),
            _colors(context),
            if (_picking)
              Padding(
                padding: EdgeInsets.symmetric(vertical: gap),
                child: ColorPad(
                  key: const Key('folder-color-pad'),
                  color: _hsv,
                  onChanged: _padMoved,
                  onEnd: _padEnded,
                ),
              ),
            SizedBox(height: gap * 1.5),
            SearchBox(
              key: const Key('folder-icon-search'),
              control: .managed(onChange: (v) => _search(v.text)),
              size: .sm,
              hint: 'Search icons',
            ),
            SizedBox(height: gap),
            Expanded(child: _grid(context)),
          ],
        ),
      ),
    );
  }

  /// The folder as it will look, and Reset.
  Widget _preview(BuildContext context) {
    final color = folderColor(_look, context.tokens.named);
    final plain = _look.icon == null && _look.color == null;
    return Row(
      children: [
        Icon(
          folderIcon(_look),
          key: const Key('folder-look-preview'),
          size: 28,
          color: color ?? context.theme.colors.mutedForeground,
        ),
        SizedBox(width: context.tokens.gap * 1.5),
        Expanded(
          child: Text(
            widget.folder.name,
            style: context.text.lg.semiBold,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        FButton(
          key: const Key('folder-look-reset'),
          variant: .ghost,
          size: .sm,
          mainAxisSize: .min,
          onPress: plain ? null : () => _set(_look.withIcon(null).withColor(null)),
          child: const Text('Reset'),
        ),
      ],
    );
  }

  Widget _colors(BuildContext context) {
    final named = context.tokens.named;
    final custom = ref.watch(customColorsPreference.provider);
    Widget swatch(String key, String? value, Color? fill, String label) => ToolbarButton(
      key: Key(key),
      icon: _Dot(fill),
      label: label,
      lit: _isColor(value),
      onPress: () => _set(_look.withColor(value)),
    );
    return Wrap(
      children: [
        swatch('folder-color-none', null, null, 'Default'),
        for (final (name, label) in folderColors)
          swatch('folder-color-$name', name, namedFolderColor(name, named), label),
        ToolbarButton(
          key: const Key('folder-color-add'),
          icon: const Icon(AppIcons.add),
          label: 'Custom Color',
          lit: _picking,
          onPress: _openPad,
        ),
        for (final hex in custom)
          swatch('folder-color-$hex', hex, folderColor(FolderLook(color: hex), named), hex),
      ],
    );
  }

  Widget _grid(BuildContext context) {
    final query = _query.trim();
    if (_icons.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: Text(nothingFound(query), key: const Key('folder-icon-none'), style: context.text.mutedSm),
      );
    }
    Widget label(String text) => SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: context.tokens.gap / 2),
        child: Text(text, style: context.text.mutedSm),
      ),
    );
    if (query.isNotEmpty) {
      return CustomScrollView(
        key: const Key('folder-icon-grid'),
        slivers: [_iconGrid(context, _icons), _end(context)],
      );
    }
    // Suggested first (the plain folder leading), then every other icon A–Z.
    final suggested = {for (final n in suggestedFolderIcons) lucideIcons[n]};
    return CustomScrollView(
      key: const Key('folder-icon-grid'),
      slivers: [
        label('Suggested'),
        _iconGrid(context, suggestedFolderIcons),
        label('All Icons'),
        _iconGrid(context, [
          for (final n in _icons)
            if (!suggested.contains(lucideIcons[n])) n,
        ]),
        _end(context),
      ],
    );
  }

  Widget _end(BuildContext context) => SliverToBoxAdapter(child: SizedBox(height: context.tokens.padding));

  /// A grid of [names]; `folder` is the plain folder (no icon in the file).
  Widget _iconGrid(BuildContext context, List<String> names) => SliverGrid.builder(
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 48, mainAxisExtent: 44),
    itemCount: names.length,
    itemBuilder: (context, i) {
      final name = names[i];
      final plain = name == 'folder';
      return Center(
        child: ToolbarButton(
          key: Key('folder-icon-$name'),
          icon: Icon(lucideIcons[name]),
          label: plain ? 'Folder' : name,
          lit: plain ? _look.icon == null : sameIcon(_look.icon, name),
          onPress: () => _set(_look.withIcon(plain ? null : name)),
        ),
      );
    },
  );
}

/// A colour's dot; without one, the default's ring.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: color == null ? Border.all(color: context.theme.colors.mutedForeground, width: 1.5) : null,
    ),
  );
}
