import 'package:flutter/widgets.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';

/// Where a command is while nothing is typed: the open file's, where to go, what to make, the rest.
enum CommandSection { file, go, make, more }

/// A command of the palette. Whoever opens the palette lists only the commands that apply now;
/// [shortcut] is shown beside the title (the shell binds the keys itself). [short] is its title
/// under its [section]'s heading, where the file's name is said once.
final class AppCommand {
  const AppCommand({
    required this.id,
    required this.title,
    required this.icon,
    required this.run,
    this.shortcut,
    this.section = CommandSection.more,
    this.destructive = false,
    String? short,
  }) : short = short ?? title;

  final String id;
  final String title;
  final String short;
  final CommandSection section;
  final IconData icon;
  final SingleActivator? shortcut;

  /// Red, as in a menu.
  final bool destructive;
  final VoidCallback run;
}

/// [commands] for [query]: all of them in their order when it is empty, else those whose
/// title matches it (fuzzy, as the quick switcher), best first; ties keep the order.
List<AppCommand> rankCommands(List<AppCommand> commands, String? query) {
  final q = query?.trim() ?? '';
  if (q.isEmpty) return commands;
  final matcher = FuzzyMatcher(q);
  final scored = [
    for (final (i, c) in commands.indexed)
      if (matcher.score(c.title) case final score?) (c, score, i),
  ]..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
  return [for (final (c, _, _) in FuzzyMatcher.withoutNoise(scored, (c) => c.$2)) c];
}

/// ⌘P, "Type a command": the [commands] in groups, on a big screen in columns (the open [file]'s
/// beside Go to, New under them); typed, one list ranked, each with its shortcut. A row (or ↵ for
/// the active one) closes the palette, then runs.
Future<void> showCommandPalette(
  BuildContext context,
  List<AppCommand> commands, {
  String? file,
  CommandDialogHold? hold,
}) => showCommandDialog(
  context: context,
  title: 'Commands',
  hint: 'Type a command',
  debounce: const Duration(milliseconds: 50),
  columns: true,
  hold: hold,
  results: (query) async* {
    final q = query.trim();
    if (q.isEmpty) {
      yield [
        for (final section in CommandSection.values)
          (
            label: switch (section) {
              CommandSection.file => 'This file · $file',
              CommandSection.go => 'Go to',
              CommandSection.make => 'New',
              CommandSection.more => 'More',
            },
            entries: [
              for (final c in commands)
                if (c.section == section)
                  _entry(c, Text(c.short, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
      ];
      return;
    }
    final matcher = FuzzyMatcher(q);
    yield [
      (
        label: null,
        entries: [
          for (final c in rankCommands(commands, q))
            _entry(c, MatchedText(c.title, matches: matcher.matches(c.title), keepColor: c.destructive)),
        ],
      ),
    ];
  },
);

CommandEntry _entry(AppCommand command, Widget title) => CommandEntry(
  key: ValueKey('command:${command.id}'),
  icon: command.icon,
  title: title,
  details: switch (command.shortcut) {
    null => null,
    final keys => Text(shortcutLabel(keys)),
  },
  destructive: command.destructive,
  onPress: command.run,
);
