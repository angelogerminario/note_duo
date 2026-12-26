import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import '../platform/file_dialogs.dart';
import '../platform/theme_files.dart';
import 'theme_importer.dart';
import 'theme_transfer.dart';

/// A theme added in the import panel, and whether to use it now.
typedef ImportedTheme = ({KeptTheme theme, bool use});

/// Opens the panel that adds a theme from a file, a link or pasted ([ThemeAdder]); null when it
/// was closed without one.
Future<ImportedTheme?> importTheme(BuildContext context) => openScrollingPanel<ImportedTheme>(
  context,
  (_) => Builder(builder: (panel) => ThemeAdder(onAdded: (added) => Navigator.of(panel).pop(added))),
  title: 'Import a Theme',
);

/// Adding a theme by hand (internal 1244): a Note Duo theme file chosen, linked or pasted
/// is read after a short pause, a link's theme downloaded, and shown in light and dark with
/// its name and the fonts it brings; Add keeps it in the vault (its fonts downloaded there first),
/// Add and Use also picks it. A theme the vault has already isn't added twice.
class ThemeAdder extends ConsumerStatefulWidget {
  const ThemeAdder({super.key, required this.onAdded});

  final ValueChanged<ImportedTheme> onAdded;

  /// How long typing rests before what is in the field is read (a link fetched).
  static const pause = Duration(milliseconds: 400);

  @override
  ConsumerState<ThemeAdder> createState() => _ThemeAdderState();
}

class _ThemeAdderState extends ConsumerState<ThemeAdder> {
  final _text = TextEditingController();
  final _name = TextEditingController();
  Timer? _wait;

  /// Counts reads: an answer for a field changed since is dropped.
  var _reading = 0;
  var _busy = false;
  String? _error, _adding;
  ThemeImport? _theme;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _wait?.cancel();
    _reading++;
    setState(() {
      _theme = null;
      _error = null;
      _busy = false;
    });
    if (text.trim().isEmpty) return;
    _wait = Timer(ThemeAdder.pause, () => unawaited(_read(text)));
  }

  Future<void> _read(String text, {String? fileName}) async {
    final reading = ++_reading;
    setState(() => _busy = true);
    String? error;
    ThemeImport? theme;
    try {
      theme = await ref.read(themeImporterProvider).read(text, fileName: fileName);
    } on Object catch (e) {
      error = themeProblem(e);
    }
    if (!mounted || reading != _reading) return;
    setState(() {
      _busy = false;
      _error = error;
      _theme = theme;
      if (theme != null) _name.text = theme.doc.name ?? '';
    });
  }

  Future<void> _choose() async {
    final ({String name, String text})? file;
    try {
      file = await ref.read(themeFilesProvider).open();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = e is FileDialogUnavailable ? e.message : 'This file can’t be read as text.');
      return;
    }
    if (file == null || !mounted) return;
    _wait?.cancel();
    _text.text = file.text;
    await _read(file.text, fileName: file.name);
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || text.trim().isEmpty || !mounted) return;
    _text.text = text;
    _wait?.cancel();
    await _read(text);
  }

  Future<void> _add({required bool use}) async {
    final theme = _theme;
    if (theme == null) return;
    final typed = _name.text.trim();
    final name = typed.isNotEmpty ? typed : theme.doc.name ?? 'Imported Theme';
    setState(() => _adding = theme.fonts.isEmpty ? 'Adding…' : 'Downloading ${theme.fonts.join(', ')}…');
    final kept = await ref.read(themeImporterProvider).keep(theme, name: name, wanted: () => mounted);
    if (!mounted) return;
    if (kept != null) return widget.onAdded((theme: kept, use: use));
    setState(() {
      _adding = null;
      _error = 'Open a vault first. Themes are saved in it.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final gap = tokens.gap;
    final theme = _theme;
    final whole = theme == null ? null : themeLook(theme.doc);
    final adding = _adding;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        Text('Choose a Note Duo theme file, or paste its text or a link to it.', style: context.text.mutedSm),
        FTextField(
          key: const Key('theme-add-text'),
          control: .managed(controller: _text, onChange: (v) => _changed(v.text)),
          hint: 'A link or a theme',
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          enabled: adding == null,
        ),
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            _button('theme-add-paste', 'Paste', AppIcons.paste, adding == null ? _paste : null),
            _button('theme-add-file', 'Choose File…', FLucideIcons.fileUp, adding == null ? _choose : null),
          ],
        ),
        if (_busy)
          Row(
            key: const Key('theme-add-reading'),
            spacing: gap,
            children: [
              const ButtonSpinner(),
              Text('Reading the theme…', style: context.text.mutedSm),
            ],
          ),
        if (_error case final error?)
          ErrorAlert(key: const Key('theme-add-error'), title: 'Couldn’t read the theme', message: error),
        if (theme != null && whole != null) ...[
          Row(
            spacing: gap,
            children: [
              for (final brightness in const [Brightness.light, Brightness.dark])
                Expanded(
                  child: PickedRing(
                    picked: false,
                    radius: context.theme.style.borderRadius.md,
                    child: ThemeSketch(whole, brightness),
                  ),
                ),
            ],
          ),
          if (_mended(theme.doc) case final n when n > 0)
            Text(
              n == 1 ? '1 color adjusted for reading' : '$n colors adjusted for reading',
              key: const Key('theme-add-mended'),
              style: context.text.mutedSm,
            ),
          FTextField(
            key: const Key('theme-add-name'),
            control: .managed(controller: _name),
            label: const Text('Name'),
            enabled: adding == null,
          ),
          if (theme.fonts.isNotEmpty)
            Text(
              'Fonts: ${theme.fonts.join(', ')}, downloaded into the vault.',
              key: const Key('theme-add-fonts'),
              style: context.text.mutedSm,
            ),
          Wrap(
            spacing: gap,
            runSpacing: gap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FButton(
                key: const Key('theme-add-use'),
                mainAxisSize: .min,
                onPress: adding == null ? () => unawaited(_add(use: true)) : null,
                child: const Text('Add and Use'),
              ),
              FButton(
                key: const Key('theme-add-save'),
                variant: .outline,
                mainAxisSize: .min,
                onPress: adding == null ? () => unawaited(_add(use: false)) : null,
                child: const Text('Add'),
              ),
              if (adding != null) ...[const ButtonSpinner(), Text(adding, style: context.text.mutedSm)],
            ],
          ),
        ],
      ],
    );
  }

  /// How many of [doc]'s own colours are moved to be read, by day and by night.
  static int _mended(ThemeDoc doc) {
    final vault = const VaultThemes().withTheme('new', doc);
    return ThemeBrightness.values.fold(
      0,
      (n, mode) => n + resolveColors(const ThemeOptions(theme: 'vault:new'), vault, mode).mended.length,
    );
  }

  Widget _button(String key, String label, IconData icon, VoidCallback? onPress) => FButton(
    key: Key(key),
    variant: .outline,
    mainAxisSize: .min,
    onPress: onPress,
    prefix: Icon(icon),
    child: Text(label),
  );
}
