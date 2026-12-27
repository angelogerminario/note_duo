import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:terminal_pty/terminal_pty.dart' show canTypePath, shellPaths;
import 'package:vault/vault.dart' show incomingName;
import 'package:xterm/xterm.dart' show Terminal;

import '../../platform/external_drop.dart';
import '../../platform/terminal.dart';
import '../../services/services.dart';

/// The open vault's shell and what it has shown (internal 1222): one per vault, started at the
/// vault's folder when the Terminal tab first shows, kept while the tab is hidden or other
/// pages open, ended with the vault (another one opened, the app quit). A shell that ends
/// says so; the next key starts a new one.
final class VaultTerminal {
  VaultTerminal(this._host, this.folder);

  final ShellHost _host;

  /// The vault's folder, where the shell starts.
  final String folder;

  /// What the view shows: the shell's screen and its scrollback.
  late final Terminal terminal = Terminal(maxLines: 10000, onOutput: _typed, onResize: _resized);

  Pty? _pty;
  StreamSubscription<String>? _output;

  /// Keys typed while the shell starts, sent once it runs.
  final _early = <int>[];
  var _starting = false, _ended = false, _disposed = false;

  /// Whether a shell runs (or is starting).
  bool get running => _pty != null || _starting;

  /// Starts the shell unless one runs or one has ended (that waits for a key).
  Future<void> ensureStarted() async {
    if (running || _ended || _disposed) return;
    _starting = true;
    try {
      final (columns, rows) = (terminal.viewWidth, terminal.viewHeight);
      final pty = await _host.start(folder, columns: columns, rows: rows);
      if (_disposed) return unawaited(pty.close());
      _pty = pty;
      // Resized while the shell started (the panel still opening, its handle dragged).
      if (terminal.viewWidth != columns || terminal.viewHeight != rows) {
        pty.resize(terminal.viewWidth, terminal.viewHeight);
      }
      if (_early.isNotEmpty) pty.write(List.of(_early));
      _early.clear();
      _output = const Utf8Decoder(allowMalformed: true)
          .bind(pty.output)
          .listen(terminal.write, onDone: () => unawaited(pty.exitCode.then((_) => _exited(pty))));
    } on Object catch (error) {
      _early.clear();
      _ended = true;
      terminal.write('Couldn’t start a shell: $error\r\n');
    } finally {
      _starting = false;
    }
  }

  void _exited(Pty pty) {
    if (_pty != pty || _disposed) return;
    _pty = null;
    _ended = true;
    unawaited(pty.close());
    terminal.write('\r\n\x1b[2m[The shell ended. Press any key for a new one.]\x1b[0m\r\n');
  }

  void _typed(String data) {
    if (_pty case final pty?) return pty.write(utf8.encode(data));
    if (_starting) return _early.addAll(utf8.encode(data));
    if (!_ended) return;
    _ended = false;
    unawaited(ensureStarted());
  }

  void _resized(int columns, int rows, int width, int height) => _pty?.resize(columns, rows);

  /// Something dropped on the terminal (internal 1228), as the Mac's Terminal takes it: files
  /// and folders from Finder type their paths at the prompt (quoted, a space after each); a
  /// picture that comes as data (Photos, a browser) is saved in a temporary folder first and
  /// its path typed (the folders go when the terminal ends); text is pasted. False when a name has
  /// control characters: nothing is typed.
  Future<bool> drop(ExternalDrop drop) async {
    final content = await drop.content, text = content.text;
    final paths = content.paths.isNotEmpty || text != null || content.files.isEmpty
        ? content.paths
        : await _saved(content.files);
    if (_disposed) return true;
    if (!paths.every(canTypePath)) return false;
    if (paths.isNotEmpty) {
      terminal.textInput(shellPaths(Platform.operatingSystem, paths));
    } else if (text != null) {
      terminal.paste(text);
    }
    return true;
  }

  final _dropFolders = <Directory>[];

  Future<List<String>> _saved(List<DroppedFile> files) async {
    final folder = await Directory.systemTemp.createTemp('Note Duo drop ');
    _dropFolders.add(folder);
    final now = DateTime.now();
    return [for (final (i, f) in files.indexed) await _savedIn(folder, i, f.fileName(now), f)];
  }

  /// [file] in [folder], where the other app's copy of it goes too; two of one name keep apart.
  Future<String> _savedIn(Directory folder, int index, String fileName, DroppedFile file) async {
    final name = incomingName(fileName.replaceAll(RegExp(r'[/\\]'), ' ')) ?? 'File ${index + 1}';
    var to = File('${folder.path}/$name');
    if (await to.exists()) to = File('${folder.path}/${index + 1} $name');
    if (file.path case final path?) {
      await File(path).copy(to.path);
    } else {
      await to.writeAsBytes(file.bytes!);
    }
    return to.path;
  }

  /// Ends the shell (the vault closed).
  Future<void> dispose() async {
    _disposed = true;
    final pty = _pty;
    _pty = null;
    unawaited(_output?.cancel());
    await pty?.close();
    for (final folder in _dropFolders) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // already gone
      }
    }
  }
}

/// The open vault's [VaultTerminal]; null while no vault is open and on phones and tablets.
/// Kept alive (not auto-disposed): the shell lives on while the tab is hidden.
final vaultTerminalProvider = Provider<VaultTerminal?>((ref) {
  final host = ref.watch(shellHostProvider);
  final root = ref.watch(openVaultProvider.select((s) => s.value?.root));
  if (host == null || root == null) return null;
  final session = VaultTerminal(host, root);
  ref.onDispose(() => unawaited(session.dispose()));
  return session;
});
