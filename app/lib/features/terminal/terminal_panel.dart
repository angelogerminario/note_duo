import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart' show ColorSlots;
import 'package:xterm/xterm.dart';

import '../../design/design.dart';
import '../../platform/external_drop.dart';
import '../../platform/primary_selection.dart';
import 'terminal_cell.dart';
import 'terminal_session.dart';

/// The Terminal tab's page (internal 1222): the vault's shell ([vaultTerminalProvider]) in
/// xterm's view, in JetBrains Mono at the app's mono size (internal 1232) and in its colours;
/// the shell starts when the tab first shows. Copy and paste with the system's keys (⌘C ⌘V on
/// the Mac, Ctrl+Shift+C and Ctrl+Shift+V elsewhere); on Windows also as its own terminals do:
/// Ctrl+C with something selected, Ctrl+V, and a right click (copies what is selected, else
/// pastes). On Linux a middle click pastes what was last selected.
class TerminalPanel extends ConsumerStatefulWidget {
  const TerminalPanel({super.key});

  @override
  ConsumerState<TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends ConsumerState<TerminalPanel> {
  final _controller = TerminalController();
  final _focus = FocusNode(debugLabel: 'terminal');

  @override
  void initState() {
    super.initState();
    // The tab picked: the keys go to the shell (the tab's own button had them).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _windows => defaultTargetPlatform == TargetPlatform.windows;

  /// What is selected, to the clipboard; false when nothing is.
  bool _copy(VaultTerminal session) {
    final selection = _controller.selection;
    if (selection == null) return false;
    unawaited(Clipboard.setData(ClipboardData(text: session.terminal.buffer.getText(selection))));
    _controller.clearSelection();
    return true;
  }

  /// Ctrl+C copies on Windows while something is selected; else it goes to the program (stop).
  KeyEventResult _key(VaultTerminal session, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    final copies =
        _windows &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyC &&
        keys.isControlPressed &&
        !keys.isShiftPressed &&
        !keys.isAltPressed;
    return copies && _copy(session) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  Future<void> _rightClick(VaultTerminal session) async {
    _focus.requestFocus();
    if (_copy(session)) return;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && mounted) session.terminal.paste(text);
  }

  Future<void> _drop(VaultTerminal session, ExternalDrop drop) async {
    final bool dropped;
    try {
      dropped = await session.drop(drop);
    } on FileSystemException {
      if (mounted) Notices.of(context).say('Couldn’t save the dropped file');
      return;
    } finally {
      unawaited(drop.content.then((content) => content.discard()));
    }
    if (dropped || !mounted) return;
    await showMessage(
      context,
      key: const Key('terminal-drop-refused'),
      title: 'Couldn’t drop the file',
      message: 'Its name has hidden control characters. Rename it first.',
    );
  }

  /// Several lines pasted into a shell that would run each at once.
  Future<void> _askPaste(String text, VoidCallback paste) async {
    final lines = '\r'.allMatches(text.trimRight()).length + 1;
    final shown = text.replaceAll('\r', '\n').trimRight();
    final yes = await askConfirm(
      context,
      id: 'terminal-paste',
      title: lines == 1 ? 'Run the pasted line?' : 'Run $lines pasted lines?',
      message: shown.length > 500 ? '${shown.substring(0, 500)}…' : shown,
      action: 'Paste',
    );
    if (!mounted) return;
    if (yes) paste();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(vaultTerminalProvider);
    if (session == null) return Text('No vault is open', style: context.text.mutedSm);
    session.terminal.onLinesPasted = (text, paste) => unawaited(_askPaste(text, paste));
    // After the first layout, so the shell starts at the view's size.
    WidgetsBinding.instance.addPostFrameCallback((_) => session.ensureStarted());
    // The theme's mono size, its cells on whole pixels (internal 1232).
    final cell = terminalCell(context.text.mono.fontSize ?? 12, MediaQuery.devicePixelRatioOf(context));
    // Files dropped from Finder (or a picture from Photos) type their paths (internal 1228).
    return ExternalDropRegion(
      hint: (drag) => DropHint(
        drag.isText
            ? 'Paste the text'
            : (drag.files ?? 0) + (drag.folders ?? 0) > 1
            ? 'Type their paths'
            : 'Type its path',
      ),
      onDrop: (drop, _) {
        unawaited(_drop(session, drop));
        _focus.requestFocus();
      },
      child: PixelAligned(
        child: PrimarySelectionArea(
          selected: () {
            final range = _controller.selection;
            return range == null ? null : session.terminal.buffer.getText(range);
          },
          // A program that takes the mouse gets the click itself.
          onPaste: (text, _) {
            if (session.terminal.mouseMode == MouseMode.none) session.terminal.paste(text);
          },
          child: TerminalView(
            session.terminal,
            key: const Key('terminal-view'),
            controller: _controller,
            theme: terminalTheme(context.tokens),
            textStyle: TerminalStyle(
              fontFamily: terminalFontFamily,
              fontSize: cell.fontSize,
              height: cell.height,
            ),
            backgroundOpacity: 0, // the panel's own colour
            focusNode: _focus,
            shortcuts: terminalShortcuts(defaultTargetPlatform),
            onKeyEvent: (_, event) => _key(session, event),
            onSecondaryTapDown: _windows ? (_, _) => unawaited(_rightClick(session)) : null,
          ),
        ),
      ),
    );
  }
}

/// Copy, paste and select all on each system. Not Ctrl+A outside Apple's: shells use it
/// (the line's start).
Map<ShortcutActivator, Intent> terminalShortcuts(TargetPlatform platform) => switch (platform) {
  TargetPlatform.macOS || TargetPlatform.iOS => {
    const SingleActivator(LogicalKeyboardKey.keyC, meta: true): CopySelectionTextIntent.copy,
    const SingleActivator(LogicalKeyboardKey.keyV, meta: true): const PasteTextIntent(
      SelectionChangedCause.keyboard,
    ),
    const SingleActivator(LogicalKeyboardKey.keyA, meta: true): const SelectAllTextIntent(
      SelectionChangedCause.keyboard,
    ),
  },
  _ => {
    const SingleActivator(LogicalKeyboardKey.keyC, control: true, shift: true): CopySelectionTextIntent.copy,
    const SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true): const PasteTextIntent(
      SelectionChangedCause.keyboard,
    ),
    if (platform == TargetPlatform.windows)
      const SingleActivator(LogicalKeyboardKey.keyV, control: true): const PasteTextIntent(
        SelectionChangedCause.keyboard,
      ),
  },
};

/// The terminal's colours: the text, the cursor and the selection from the app's theme; the
/// sixteen colours programs ask for by number (ANSI) the theme's `terminal.*` (VS Code's
/// terminal's by default, FILE_FORMATS.md).
TerminalTheme terminalTheme(DuoTokens tokens) {
  final colors = tokens.colors;
  final ansi = [for (final key in ColorSlots.terminal) tokens.color(key)];
  return TerminalTheme(
    cursor: colors.foreground,
    selection: colors.primary.withValues(alpha: 0.3),
    foreground: colors.foreground,
    background: colors.background,
    black: ansi[0],
    red: ansi[1],
    green: ansi[2],
    yellow: ansi[3],
    blue: ansi[4],
    magenta: ansi[5],
    cyan: ansi[6],
    white: ansi[7],
    brightBlack: ansi[8],
    brightRed: ansi[9],
    brightGreen: ansi[10],
    brightYellow: ansi[11],
    brightBlue: ansi[12],
    brightMagenta: ansi[13],
    brightCyan: ansi[14],
    brightWhite: ansi[15],
    searchHitBackground: colors.primary.withValues(alpha: 0.25),
    searchHitBackgroundCurrent: colors.primary.withValues(alpha: 0.5),
    searchHitForeground: colors.foreground,
  );
}
