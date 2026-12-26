// The Terminal tab (internal 1222): on computers the right panel has Outline | Links | Terminal,
// the vault's shell started at its folder when the tab first shows, kept while the tab is
// hidden, a new one on a key after it ends; none on phones and tablets, whatever the window's
// width. The shell is a fake; the real one is `terminal_pty`'s (tested there).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform, ProcessSignal;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/terminal/terminal_panel.dart';
import 'package:note_duo/features/terminal/terminal_session.dart' show VaultTerminal;
import 'package:note_duo/platform/terminal.dart';
import 'package:note_duo/workspace/workspace.dart' show Destination;
import 'package:xterm/xterm.dart' show CellOffset, Terminal, TerminalView;

import '../layout_rules.dart';
import '../platform/external_drop_test.dart' show pngDrop, sendDrop;
import 'support.dart';

final class FakePty implements Pty {
  FakePty(this.folder, this.columns, this.rows);

  final String folder;
  int columns, rows;
  final _output = StreamController<Uint8List>();
  final _exit = Completer<int?>();
  final typed = StringBuffer();
  bool closed = false;

  void print(String text) => _output.add(utf8.encode(text));

  void end(int code) {
    unawaited(_output.close());
    _exit.complete(code);
  }

  @override
  int get pid => 1;
  @override
  Stream<Uint8List> get output => _output.stream;
  @override
  Future<int?> get exitCode => _exit.future;
  @override
  void write(List<int> bytes) => typed.write(utf8.decode(bytes));
  @override
  void resize(int columns, int rows) {
    this.columns = columns;
    this.rows = rows;
  }

  @override
  void kill([ProcessSignal signal = ProcessSignal.sigterm]) {}
  @override
  Future<void> close() async {
    closed = true;
    if (!_exit.isCompleted) end(-1);
  }
}

final class FakeShellHost implements ShellHost {
  final started = <FakePty>[];

  @override
  Future<Pty> start(String folder, {required int columns, required int rows}) async {
    final shell = FakePty(folder, columns, rows);
    started.add(shell);
    return shell;
  }
}

const _notes = {'Ideas.md': '# Ideas\n\n## One'};
const _wide = Size(1100, 800);
Finder _key(String k) => find.byKey(Key(k));
Terminal _screen(WidgetTester tester) => tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
String _text(Terminal t) =>
    [for (var i = 0; i < t.buffer.lines.length; i++) t.buffer.lines[i].toString()].join('\n');

Future<void> _pump(WidgetTester tester, ShellHost? host) async {
  await pumpNoteDuo(
    tester,
    await hostWith(_notes),
    alphaOpen(),
    size: _wide,
    overrides: [shellHostProvider.overrideWithValue(host)],
  );
  tabsOf(tester).open(note('Ideas.md'));
  await tester.pumpAndSettle();
  await tester.tap(_key('toggle-inspector'));
  await tester.pumpAndSettle();
}

Future<void> _showTerminal(WidgetTester tester) async {
  // The test font is twice as wide as the app's: the tabs scroll (whole ones: panel_tabs_test.dart).
  await tester.ensureVisible(find.text('Terminal'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Terminal'));
  await tester.pumpAndSettle();
}

/// A host whose shell starts when [go] completes.
final class _SlowHost implements ShellHost {
  final go = Completer<void>();
  FakePty? started;

  @override
  Future<Pty> start(String folder, {required int columns, required int rows}) async {
    await go.future;
    return started = FakePty(folder, columns, rows);
  }
}

void main() {
  test('keys typed while the shell starts are sent once it runs', () async {
    final host = _SlowHost();
    final session = VaultTerminal(host, '/vault');
    final starting = session.ensureStarted();
    session.terminal.textInput('ls');
    host.go.complete();
    await starting;
    session.terminal.textInput('\r');
    expect(host.started!.typed.toString(), 'ls\r');
    await session.dispose();
  });

  test('resized while the shell starts: it is told once it runs', () async {
    final host = _SlowHost();
    final session = VaultTerminal(host, '/vault');
    session.terminal.resize(80, 24);
    final starting = session.ensureStarted();
    session.terminal.resize(60, 30);
    host.go.complete();
    await starting;
    expect((host.started!.columns, host.started!.rows), (60, 30));
    await session.dispose();
  });

  testWidgets("the right panel's Terminal tab: the vault's shell, at its folder and the view's size", (
    tester,
  ) async {
    final host = FakeShellHost();
    await _pump(tester, host);
    expect(host.started, isEmpty, reason: 'no shell before the tab shows');
    await _showTerminal(tester);
    expect(_key('terminal-view'), findsOneWidget);
    expect(host.started, hasLength(1));
    final shell = host.started.single;
    expect(shell.folder, '/memory/Alpha');
    expect(shell.columns, greaterThan(10), reason: "the view's width in cells, not a default");
    expectClear(tester, _key('terminal-view'), _key('inspector-tabs'));

    // What it prints shows; what is typed reaches it.
    shell.print('hi from the shell\r\n');
    await tester.pumpAndSettle();
    expect(_text(_screen(tester)), contains('hi from the shell'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(shell.typed.toString(), '\r');

    // Hidden and shown again: the same shell, and what it showed.
    await tester.ensureVisible(find.text('Outline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();
    expect(_key('terminal-view'), findsNothing);
    await _showTerminal(tester);
    expect(host.started, hasLength(1));
    expect(_text(_screen(tester)), contains('hi from the shell'));

    // It ends: it says so, and the next key starts a new one.
    shell.end(0);
    await tester.pumpAndSettle();
    expect(_text(_screen(tester)), contains('The shell ended'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(host.started, hasLength(2));
    expect(shell.typed.toString(), '\r', reason: 'the key only starts the new one');

    await closeApp(tester);
    expect(host.started.last.closed, isTrue, reason: 'the shell ends with the app');
  });

  testWidgets('a drop types its files’ paths, quoted, as the Mac’s Terminal; a picture without one is '
      'saved first; text is pasted (internal 1228)', (tester) async {
    final host = FakeShellHost();
    await _pump(tester, host);
    await _showTerminal(tester);
    final shell = host.started.single;
    final at = tester.getCenter(_key('terminal-view'));
    await sendDrop(tester, 'drop', {
      'x': at.dx,
      'y': at.dy,
      'files': [
        {'path': '/Users/me/My Photos/cat.png', 'extension': 'png', 'image': true, 'name': 'cat.png'},
      ],
      'paths': ['/Users/me/My Photos/cat.png', '/Users/me/Folder'],
    });
    expect(
      shell.typed.toString(),
      Platform.isWindows
          ? "'/Users/me/My Photos/cat.png' /Users/me/Folder "
          : r'/Users/me/My\ Photos/cat.png /Users/me/Folder ',
    );

    shell.typed.clear();
    await sendDrop(tester, 'drop', pngDrop(at));
    // The picture is written with real (asynchronous) file calls: let them run.
    for (var i = 0; i < 100 && shell.typed.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    final typed = shell.typed.toString();
    expect(typed, endsWith(Platform.isWindows ? ".png' " : '.png '));
    final saved = File(typed.trim().replaceAll(r'\ ', ' ').replaceAll("'", ''));
    expect(saved.readAsBytesSync(), [1, 2], reason: 'the picture, saved where its path says');

    shell.typed.clear();
    await sendDrop(tester, 'drop', {'x': at.dx, 'y': at.dy, 'text': 'echo hi'});
    expect(shell.typed.toString(), 'echo hi');
    await closeApp(tester);
    for (var i = 0; i < 100 && saved.parent.existsSync(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(saved.parent.existsSync(), isFalse, reason: 'its folder goes when the terminal ends');
  });

  testWidgets(
    'the panel widens well past a third of the window (internal 1229); the shell gets the new size',
    (tester) async {
      final host = FakeShellHost();
      await pumpNoteDuo(
        tester,
        await hostWith(_notes),
        alphaOpen(),
        size: const Size(1400, 800),
        overrides: [shellHostProvider.overrideWithValue(host)],
      );
      tabsOf(tester).open(note('Ideas.md'));
      await tester.pumpAndSettle();
      await tester.tap(_key('toggle-inspector'));
      await tester.pumpAndSettle();
      await _showTerminal(tester);
      final shell = host.started.single;
      final before = shell.columns;
      // A long session, then `clear` (the old lines came back at every step and the prompt was gone,
      // internal 1358).
      shell.print('${'old line\r\n' * 200}\x1b[H\x1b[2J\x1b[3Jhello\r\nprompt> ');
      await tester.pumpAndSettle();
      final column = find.byKey(const ValueKey('inspector-column'));
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey("[<'inspector-column'>]-edge"))),
      );
      for (var i = 0; i < 40; i++) {
        await drag.moveBy(Offset(i < 30 ? -20 : 10, 0));
        await tester.pump();
        final screen = _screen(tester);
        expect(shell.columns, screen.viewWidth, reason: 'told at every step');
        expect(_text(screen).trimRight(), 'hello\nprompt>');
        expect(screen.buffer.cursorX, 'prompt> '.length);
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(tester.getSize(column).width, greaterThan(1400 / 3 + 50));
      expect(shell.columns, greaterThan(before + 10), reason: 'the shell is told its new width');
      expect(shell.columns, _screen(tester).viewWidth);
      expect(tester.getSize(find.byType(TerminalView)).width, greaterThan(tester.getSize(column).width - 80));
      await closeApp(tester);
    },
  );

  testWidgets('Windows: Ctrl+C copies what is selected, else stops the program; a right click pastes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
      return call.method == 'Clipboard.getData' ? {'text': clipboard} : null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final host = FakeShellHost();
    await _pump(tester, host);
    await _showTerminal(tester);
    final shell = host.started.single..print('hello world');
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyC, control: true);
    expect((clipboard, shell.typed.toString()), (null, '\x03'));

    shell.typed.clear();
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    final buffer = view.terminal.buffer;
    view.controller!.setSelection(
      buffer.createAnchorFromOffset(const CellOffset(0, 0)),
      buffer.createAnchorFromOffset(const CellOffset(5, 0)),
    );
    await tester.pump();
    await press(tester, LogicalKeyboardKey.keyC, control: true);
    expect((clipboard, shell.typed.toString()), ('hello', ''));
    expect(view.controller!.selection, isNull);

    await tester.tapAt(tester.getCenter(find.byType(TerminalView)), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(shell.typed.toString(), 'hello');
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on other pages too (not only notes)', (tester) async {
    final host = FakeShellHost();
    await _pump(tester, host);
    tabsOf(tester).open(Destination.home);
    await tester.pumpAndSettle();
    await _showTerminal(tester);
    expect(_key('terminal-view'), findsOneWidget);
    expect(find.text('Only notes have an outline and links'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('no shell (a phone, a tablet in a wide window): no Terminal tab, no command', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS; // the palette's keys
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _pump(tester, null);
    expect(_key('inspector'), findsOneWidget);
    expect(find.text('Links'), findsOneWidget);
    expect(find.text('Terminal'), findsNothing);
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    final dialog = _key('command-dialog');
    await tester.enterText(find.descendant(of: dialog, matching: find.byType(EditableText)), 'terminal');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Show Terminal'), findsNothing);
    await closeApp(tester);
  });

  testWidgets("the palette's Show Terminal opens the panel on the Terminal tab", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final host = FakeShellHost();
    await _pump(tester, host);
    await tester.tap(_key('toggle-inspector')); // hidden again
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    final dialog = _key('command-dialog');
    await tester.enterText(find.descendant(of: dialog, matching: find.byType(EditableText)), 'terminal');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Terminal'));
    await tester.pumpAndSettle();
    expect(_key('terminal-view'), findsOneWidget);
    expect(host.started, hasLength(1));
    await closeApp(tester);
  });

  test('a shell only where the system can start one: not on iOS or Android, whatever the layout', () {
    for (final (platform, shell) in [
      (TargetPlatform.iOS, false),
      (TargetPlatform.android, false),
      (TargetPlatform.macOS, true), // this test runs on a Mac or Linux
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      expect(container.read(shellHostProvider) != null, shell, reason: '$platform');
      container.dispose();
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test("copy and paste keys: the Mac's ⌘; elsewhere Ctrl+Shift, Ctrl+V on Windows, never Ctrl+A", () {
    bool has(
      TargetPlatform p,
      LogicalKeyboardKey key, {
      bool meta = false,
      bool control = false,
      bool shift = false,
    }) => terminalShortcuts(p).keys.whereType<SingleActivator>().any(
      (a) => a.trigger == key && a.meta == meta && a.control == control && a.shift == shift,
    );
    expect(has(TargetPlatform.macOS, LogicalKeyboardKey.keyC, meta: true), isTrue);
    expect(has(TargetPlatform.macOS, LogicalKeyboardKey.keyV, meta: true), isTrue);
    expect(has(TargetPlatform.linux, LogicalKeyboardKey.keyC, control: true, shift: true), isTrue);
    expect(has(TargetPlatform.linux, LogicalKeyboardKey.keyV, control: true, shift: true), isTrue);
    expect(has(TargetPlatform.linux, LogicalKeyboardKey.keyV, control: true), isFalse);
    expect(has(TargetPlatform.windows, LogicalKeyboardKey.keyV, control: true), isTrue);
    for (final p in [TargetPlatform.linux, TargetPlatform.windows]) {
      expect(has(p, LogicalKeyboardKey.keyA, control: true), isFalse, reason: 'the shell\'s line start');
    }
  });
}
