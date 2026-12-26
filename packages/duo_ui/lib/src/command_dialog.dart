import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'app_dialog.dart';
import 'command_search.dart';
import 'menu_sheet.dart' show menusAreSheets;
import 'sheets.dart';
import 'theme_styles.dart' show recolored;
import 'tokens.dart';

// The command dialog: a quick switcher's or a command palette's frame: a search field over groups
// of forui items (command_search.dart). forui has no command widget: typing, ↑ ↓ ↵ and Esc are
// ours. A box in the middle of a big screen, a sheet with a title on a phone; in a page, `CommandSearch` by itself.

/// A row of a command dialog: its [icon], [title], an optional [subtitle] under it and
/// [details] at its end. Pressed (or ↵ while it is the active row), the dialog closes, then
/// [onPress] runs.
final class CommandEntry {
  const CommandEntry({
    this.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.details,
    this.filters = const {},
    this.more = false,
    this.about,
    this.destructive = false,
    required this.onPress,
  });

  final Key? key;
  final IconData icon;
  final Widget title;
  final Widget? subtitle;
  final Widget? details;

  /// The [CommandFilter]s it is shown under.
  final Set<String> filters;

  /// Only shown once one of its [filters] is picked (past the best few of its kind).
  final bool more;

  /// What it is a row of, for the page beside the rows ([CommandBeside]).
  final Object? about;

  /// Red, as a menu's.
  final bool destructive;
  final VoidCallback onPress;
}

/// What a command dialog with room shows beside its rows: a look at the active row's
/// [CommandEntry.about] (null: a row without one, or none). Asked again at each arrow key: what takes
/// time to load or draw waits until the row stays.
typedef CommandBeside = Widget Function(BuildContext context, Object? about);

/// A group of rows, under its `label` when it has one.
typedef CommandGroup = ({String? label, List<CommandEntry> entries});

/// A kind of result a command dialog can be narrowed to, with how many there are: a chip under the
/// field. [cap]: the most that are looked for; that many shows as "50+".
final class CommandFilter {
  const CommandFilter(this.id, this.label, {this.cap = 1 << 30});

  final String id;
  final String label;
  final int cap;
}

/// How long after the typing stops the rows are asked for.
const commandDebounce = Duration(milliseconds: 120);

/// An open command dialog in its opener's hand: closed from outside, and [keys] that work while it is
/// open (the page's own don't reach it).
class CommandDialogHold {
  CommandDialogHold({this.keys = const {}});

  final Map<ShortcutActivator, VoidCallback> keys;
  BuildContext? _inside;

  /// Closes it; whether it was open.
  bool close() {
    final inside = _inside;
    if (inside == null || !inside.mounted) return false;
    final route = ModalRoute.of(inside);
    if (route == null || !route.isActive) return false;
    final navigator = Navigator.of(inside);
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
    return true;
  }

  Widget _around(Widget child) => Builder(
    builder: (context) {
      _inside = context;
      return CallbackShortcuts(bindings: keys, child: child);
    },
  );
}

/// Shows the command dialog: a field with [hint], then what [results] streams for what is
/// typed (asked again [debounce] after the typing stops; each event's groups are added under
/// the last ones, the first event of a new query replaces the old rows). The first row is
/// active: ↑ and ↓ move, ↵ runs it, Esc or a tap outside closes. [empty] says that a query
/// found nothing. [filters] narrow what was found (Tab goes through them).
///
/// On a phone it is a sheet as tall as the screen, headed [title] ([hint] without one), its rows
/// down to the keyboard. With [columns], while nothing is typed a big screen has the groups in
/// columns. With [beside] and room for it, the box is wider, the active row's page at the right.
Future<void> showCommandDialog({
  required BuildContext context,
  required String hint,
  required Stream<List<CommandGroup>> Function(String query) results,
  Duration debounce = commandDebounce,
  String empty = 'No results',
  String? title,
  List<CommandFilter> filters = const [],
  bool columns = false,
  CommandBeside? beside,
  CommandDialogHold? hold,
}) {
  Widget held(Widget child) => hold == null ? child : hold._around(child);
  final sheet = menusAreSheets(context);
  CommandSearch search({CommandBeside? beside}) => CommandSearch(
    hint: hint,
    results: results,
    debounce: debounce,
    empty: empty,
    filters: filters,
    columns: columns && !sheet,
    beside: beside,
  );
  if (sheet) {
    return showAppSheet<void>(
      context: context,
      title: title ?? hint,
      builder: (_) => held(SizedBox.expand(key: const Key('command-dialog'), child: search())),
    );
  }
  return showAppDialog<void>(
    context: context,
    builder: (context) => held(
      CommandBox(
        key: const Key('command-dialog'),
        size: columns ? const Size(600, 460) : const Size(510, 360),
        wide: beside == null ? null : const Size(820, 480),
        builder: (wide) => search(beside: wide ? beside : null),
      ),
    ),
  );
}

/// The command dialog's box, in the middle of a big screen: [size] at most, times the size scaling.
class CommandBox extends StatelessWidget {
  const CommandBox({super.key, required this.size, required this.builder, this.wide});

  final Size size;

  /// Its size with a page beside the rows, narrower where the window is; null: it has none.
  final Size? wide;

  /// The narrowest with two sides.
  static const _leastWide = 600.0;

  /// The widest with one.
  static const _widest = 560.0;

  /// What is in it, with two sides or one.
  final Widget Function(bool wide) builder;

  @override
  Widget build(BuildContext context) {
    final scaling = context.tokens.scaling;
    // On the popover's colour, as shadcn/ui's command palette (a dialog on the background).
    final dialog = context.theme.dialogStyle;
    return FDialog(
      style: .delta(decoration: .value(recolored(dialog.decoration, context.tokens.ui.popover))),
      // forui's own widest, more only for two sides.
      constraints: BoxConstraints(minWidth: 280, maxWidth: math.max(_widest, (wide?.width ?? 0) * scaling)),
      animation: ModalRoute.of(context)?.animation,
      builder: (context, style) => LayoutBuilder(
        builder: (context, box) {
          final two = wide != null && box.maxWidth >= _leastWide * scaling;
          final size = two ? wide! : this.size;
          return SizedBox(
            width: math.min(size.width * scaling, two ? box.maxWidth : _widest),
            height: math.min(size.height * scaling, box.maxHeight),
            child: builder(two),
          );
        },
      ),
    );
  }
}
