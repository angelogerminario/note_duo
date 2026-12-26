import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import 'theme_list_row.dart';
import 'theme_pick.dart';

/// What the list was closed with: the theme kept, and whether to go on to what can be changed on it.
typedef _Kept = ({ThemeChoice theme, bool adjust});

/// The themes in a list, by the keys: ↑ ↓ try one on the whole app, ↵ keeps it, Esc goes back to the
/// one before, → keeps it and goes on ([onAdjust]). On a phone a sheet: a tap tries, Keep
/// keeps. The app behind isn't dimmed: it is what one looks at.
Future<void> showThemeList(BuildContext context, WidgetRef ref, {required VoidCallback onAdjust}) async {
  final before = ref.read(appearanceProvider);
  final appearance = ref.read(appearanceProvider.notifier);
  final kept = menusAreSheets(context)
      ? await showAppSheet<_Kept>(
          context: context,
          dims: false,
          builder: (_) => _ThemeList(before: before, sheet: true),
        )
      : await showAppDialog<_Kept>(
          context: context,
          dims: false,
          builder: (_) => _ThemeList(before: before, sheet: false),
        );
  // The theme tried was only shown: from the look before, as a pick anywhere else.
  appearance.show((_) => before);
  if (kept == null || !context.mounted) return;
  pickTheme(context, ref, kept.theme.id, name: kept.theme.name);
  if (kept.adjust) onAdjust();
}

class _ThemeList extends ConsumerStatefulWidget {
  const _ThemeList({required this.before, required this.sheet});

  /// The look before any was tried.
  final ThemeOptions before;
  final bool sheet;

  @override
  ConsumerState<_ThemeList> createState() => _ThemeListState();
}

class _ThemeListState extends ConsumerState<_ThemeList> {
  final _name = TextEditingController();
  final _activeRow = GlobalKey();
  late String _tried = themeInUse(ref.read(themeChoicesProvider), widget.before.theme).id;

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<ThemeChoice> get _found {
    final typed = _name.text.trim().toLowerCase();
    return [
      for (final c in ref.read(themeChoicesProvider))
        if (c.name.toLowerCase().contains(typed)) c,
    ];
  }

  void _try(String id) {
    if (id == _tried) return;
    setState(() => _tried = id);
    final before = widget.before;
    ref.read(appearanceProvider.notifier).show((_) => id == before.theme ? before : before.themed(id));
    _show();
  }

  /// Scrolls the theme tried into view.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final row = _activeRow.currentContext;
    if (row != null) Scrollable.ensureVisible(row, alignment: 0.5).ignore();
  });

  void _step(int by) {
    final found = _found;
    if (found.isEmpty) return;
    final at = found.indexWhere((c) => c.id == _tried);
    _try(found[at < 0 ? 0 : (at + by) % found.length].id);
  }

  void _keep({bool adjust = false}) {
    final theme = _found.where((c) => c.id == _tried).firstOrNull;
    if (theme != null) Navigator.of(context).pop<_Kept>((theme: theme, adjust: adjust));
  }

  void _typed() {
    final found = _found;
    setState(() {});
    if (found.isNotEmpty && !found.any((c) => c.id == _tried)) _try(found.first.id);
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _step(1);
      case LogicalKeyboardKey.arrowUp:
        _step(-1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        _keep();
      // Past the end of what is typed.
      case LogicalKeyboardKey.arrowRight
          when _name.selection.isCollapsed && _name.selection.end >= _name.text.length:
        _keep(adjust: true);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(themeChoicesProvider);
    final found = _found;
    final gap = context.tokens.gap;
    final rows = SingleChildScrollView(
      key: const Key('theme-list-rows'),
      padding: EdgeInsets.all(gap / 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (found.isEmpty)
            Padding(
              padding: EdgeInsets.all(gap * 3),
              child: Text(nothingFound(_name.text), textAlign: TextAlign.center, style: context.text.mutedSm),
            ),
          for (final c in found)
            KeyedSubtree(
              key: c.id == _tried ? _activeRow : null,
              child: ThemeListRow(
                theme: c,
                active: c.id == _tried,
                about: !widget.sheet,
                onPress: () {
                  _try(c.id);
                  if (!widget.sheet) _keep();
                },
              ),
            ),
        ],
      ),
    );
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _key,
      child: widget.sheet ? _sheet(context, found, rows) : _box(context, rows),
    );
  }

  Widget _sheet(BuildContext context, List<ThemeChoice> found, Widget rows) {
    final tokens = context.tokens;
    final name = found.where((c) => c.id == _tried).firstOrNull?.name ?? '';
    return SizedBox(
      key: const Key('theme-list'),
      height: math.min(MediaQuery.sizeOf(context).height * 0.52, 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(start: tokens.padding, end: tokens.gap),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.md.semiBold,
                  ),
                ),
                FButton(
                  key: const Key('theme-list-keep'),
                  variant: .ghost,
                  mainAxisSize: .min,
                  onPress: _keep,
                  child: Text('Keep', style: TextStyle(color: context.tokens.link)),
                ),
              ],
            ),
          ),
          Expanded(child: rows),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, Widget rows) {
    final tokens = context.tokens;
    return CommandBox(
      key: const Key('theme-list'),
      size: const Size(510, 540),
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(tokens.gap),
            child: FTextField(
              key: const Key('theme-list-field'),
              control: .managed(controller: _name, onChange: (_) => _typed()),
              autofocus: true,
              hint: 'Theme: type a name',
            ),
          ),
          const Rule(),
          Expanded(child: rows),
          if (!context.isTouch) ...[const Rule(), const ThemeListKeys()],
        ],
      ),
    );
  }
}
