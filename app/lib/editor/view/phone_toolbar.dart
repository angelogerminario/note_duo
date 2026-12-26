import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'editor_bar.dart';
import 'editor_names.dart';
import 'insert_panel.dart';
import 'table_bar.dart';
import 'toolbar_look.dart';

/// A phone's editing toolbar: one pill floating over the keyboard, one row of
/// buttons, each an icon with its name under it. A door opens its own row in the same place, ‹ back at
/// its start, which slides sideways where it is longer than its room:
///
///   Main:    Style · Heading · List · Insert (· Table in one)  ↶ (↷)  ✕
///   Style:   ‹Aa · Bold · Italic · Strike · Highlight · Code · Link  ✕
///   Heading: ‹H  · Text · H1 … H6  ✕
///   List:    ‹≡  · Bullets · Numbers · Task · Quote · Outdent · Indent  ✕
///   Insert:  ‹＋ Insert  ✕, over the panel in the keyboard's place (`InsertPanel`)
///   Table:   ‹▦  · Row · Column · Align · Chart · Delete  ✕; by itself as the caret goes into one
///
/// The rows swap with the toolbar's morph ([MorphSwitcher]). Redo is by Undo while there is something
/// to redo. It never takes the focus. A wide window's is `NoteStrip`.
class PhoneToolbar extends StatelessWidget {
  const PhoneToolbar({super.key, required this.bar});

  final EditorBar bar;

  /// Its height, on every page, and how far it floats over the keyboard.
  static const height = ToolbarNamedButton.height + 2 * ToolbarMetrics.inset, lift = ToolbarPill.lift;

  /// The widest it gets (the Duo unfolded and upright).
  static const _widest = 520.0;

  /// A page's button is this wide at least (narrower, its row slides); the table's five are all in
  /// sight on an iPhone.
  static const _least = 62.0, _leastOfTable = 48.0;

  /// ✕, Undo and a door of the main row are this wide at least (narrower, its doors slide).
  static const _end = 44.0, _gap = ToolbarMetrics.inset;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: PhoneBar.margin),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest),
        child: MorphItem(
          index: 0,
          child: ToolbarPill(
            child: SizedBox(
              height: ToolbarNamedButton.height,
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => ListenableBuilder(
                        listenable: Listenable.merge([bar.look, bar.door, bar.swap]),
                        builder: (context, _) => MorphSwitcher(child: _row(context, box.maxWidth)),
                      ),
                    ),
                  ),
                  const ToolbarDivider(),
                  ToolbarButton(
                    key: const ValueKey('toolbar Hide keyboard'),
                    icon: const Icon(AppIcons.close),
                    label: 'Hide keyboard',
                    width: _end,
                    height: ToolbarNamedButton.height,
                    onPress: bar.hideKeyboard,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _row(BuildContext context, double width) {
    final swap = bar.swap, door = bar.door.value, look = bar.look.value;
    final (key, row) = swap.open
        ? (swap.callouts ? 'callouts' : 'insert', _insertTitle(context))
        : door == null
        ? ('main', _main(context, look, width))
        : (door.name, _page(context, door, look, width));
    return SizedBox(key: ValueKey(key), width: width, child: row);
  }

  static void _tick(BuildContext context) => unawaited(context.theme.hapticFeedback.selectionClick());

  static Widget _iconOf(ToolbarDoor door) => switch (door) {
    ToolbarDoor.style => const TextFormatGlyph(),
    ToolbarDoor.heading => const Icon(FLucideIcons.heading),
    ToolbarDoor.list => const Icon(FLucideIcons.list),
    ToolbarDoor.table => const Icon(FLucideIcons.table),
  };

  Widget _main(BuildContext context, ToolbarLook look, double width) {
    void Function() to(ToolbarDoor door) => () {
      _tick(context);
      bar.open(door);
    };
    final words = !look.formats.verbatim;
    final doors = [
      (_iconOf(ToolbarDoor.style), 'Style', words ? to(ToolbarDoor.style) : null),
      (_iconOf(ToolbarDoor.heading), 'Heading', look.takesBlocks ? to(ToolbarDoor.heading) : null),
      (_iconOf(ToolbarDoor.list), 'List', look.takesBlocks ? to(ToolbarDoor.list) : null),
      (const Icon(AppIcons.add), 'Insert', words ? () => _openInsert(context) : null),
      if (look.cell != null) (_iconOf(ToolbarDoor.table), 'Table', to(ToolbarDoor.table)),
    ];
    Widget end(EditorName name) => MorphItem(
      index: doors.length,
      child: ToolbarButton(
        key: ValueKey('toolbar ${name.label}'),
        icon: Icon(name.icon),
        label: name.label,
        width: _end,
        height: ToolbarNamedButton.height,
        onPress: look.can(name) ? () => bar.press(name) : null,
      ),
    );
    final room = math.max(0.0, width - _end * (look.canRedo ? 2 : 1));
    final each = math.max(_end, room / doors.length);
    return Row(
      children: [
        SizedBox(
          width: room,
          child: ToolbarScroll(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, (icon, name, run)) in doors.indexed)
                  MorphItem(
                    index: i,
                    child: SizedBox(
                      width: each,
                      child: ToolbarNamedButton(
                        key: ValueKey('toolbar $name'),
                        icon: icon,
                        name: name,
                        onPress: run,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        end(EditorName.undo),
        if (look.canRedo) end(EditorName.redo),
      ],
    );
  }

  /// ‹ and the icon of the door that opened the page.
  Widget _back(BuildContext context, Widget icon, VoidCallback run) => MorphItem(
    index: 0,
    child: ToolbarBackChip(
      key: const ValueKey('toolbar Back'),
      icon: icon,
      onPress: () {
        _tick(context);
        run();
      },
    ),
  );

  Widget _page(BuildContext context, ToolbarDoor door, ToolbarLook look, double width) {
    final buttons = [
      for (final name in switch (door) {
        ToolbarDoor.style => EditorName.styles,
        ToolbarDoor.heading => EditorName.headings,
        ToolbarDoor.list => EditorName.lists,
        ToolbarDoor.table => const <EditorName>[],
      })
        ToolbarNamedButton(
          key: ValueKey('toolbar ${name.label}'),
          icon: Icon(name.icon),
          name: name.label.replaceFirst('Heading ', 'H'),
          label: name.label,
          lit: look.lit(name),
          onPress: look.can(name)
              ? () {
                  _tick(context);
                  bar.press(name);
                }
              : null,
        ),
      if (door == ToolbarDoor.table)
        for (final tool in bar.tableTools)
          TableToolButton(key: ValueKey('table-tool ${tool.label}'), tool: tool, bar: bar),
    ];
    final room = math.max(0.0, width - ToolbarBackChip.width - _gap);
    final each = math.max(
      door == ToolbarDoor.table ? _leastOfTable : _least,
      room / math.max(buttons.length, 1),
    );
    return Row(
      children: [
        _back(context, _iconOf(door), bar.closeDoor),
        const SizedBox(width: _gap),
        SizedBox(
          width: room,
          child: ToolbarScroll(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, button) in buttons.indexed)
                  MorphItem(
                    index: i + 1,
                    child: SizedBox(width: each, child: button),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Over the Insert panel: the way back to the keyboard (or to its tiles), and what the panel is.
  Widget _insertTitle(BuildContext context) {
    final swap = bar.swap, callouts = swap.callouts;
    return Row(
      children: [
        _back(
          context,
          Icon(callouts ? EditorName.callout.icon : AppIcons.add),
          callouts ? () => swap.callouts = false : swap.hide,
        ),
        SizedBox(width: context.tokens.gap * 1.5),
        Expanded(
          child: MorphItem(
            index: 1,
            alignment: Alignment.centerLeft,
            child: Text(
              callouts ? EditorName.callout.label : 'Insert',
              maxLines: 1,
              style: context.text.md.semiBold.copyWith(color: context.theme.colors.foreground),
            ),
          ),
        ),
      ],
    );
  }

  void _openInsert(BuildContext context) {
    _tick(context);
    bar.closeDoor();
    final screen = MediaQuery.sizeOf(context);
    bar.swap.show(
      keyboard: MediaQuery.viewInsetsOf(context).bottom,
      content: InsertPanel.heightFor(context, bar, screen.width),
      screen: screen.height,
    );
  }
}
