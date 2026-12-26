// Which files git sees and how they are stored: .gitignore and .gitattributes (nested ones
// too; git_dart's own loaders read only the root files), git_dart's pattern matching and
// line-ending conversion, and our clean/smudge filter. Configured filter commands
// (`filter.<name>.clean` in .git/config) are never run: an app doesn't start processes from a
// repository's config. A filter the app doesn't have is stored as is, except git-crypt.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;

import '../git_errors.dart';
import '../git_types.dart';
import 'flat_tree.dart';

const cryptFilterName = 'git-crypt';

/// Ignored by Note Duo even without a .gitignore: per-device state that would conflict on
/// every sync, and the vault's trash (history keeps deleted files).
const builtInIgnores = [
  '.DS_Store',
  '.trash/',
  '.obsidian/workspace.json',
  '.obsidian/workspace-mobile.json',
  '.obsidian/workspaces.json',
  '.obsidian/cache',
];

final class GitRules {
  GitRules(this.root, this.gitDir);
  final String root;
  final String gitDir;
  GitFilter? filter;

  /// Drivers that must be installed when .gitattributes names them (git's
  /// `filter.<name>.required`): without one, nothing is cleaned or checked out.
  static const requiredFilters = {cryptFilterName};

  Attributes? _attributes;
  int _infoRules = 0;
  final _loaded = <String>{};

  /// Re-reads .gitattributes on next use (start of every scan and checkout, and after
  /// one was written).
  void reload() {
    _attributes = null;
    _loaded.clear();
  }

  /// `.git/info/attributes` wins over every .gitattributes, deeper files over shallower.
  Attributes _attributesFor(String path) {
    var attributes = _attributes;
    if (attributes == null) {
      final config = _localConfig();
      attributes = _attributes = Attributes(
        autocrlf: (config['core.autocrlf'] ?? 'false').toLowerCase(),
        eol: (config['core.eol'] ?? 'native').toLowerCase(),
      )..addFile(p.join(gitDir, 'info', 'attributes'));
      _infoRules = attributes.rules.length;
    }
    final parts = path.split('/');
    for (var depth = 0; depth < parts.length; depth++) {
      final folder = parts.take(depth).join('/');
      if (!_loaded.add(folder)) continue;
      final text = readAttributes(folder);
      if (text == null) continue;
      final rules = (Attributes()..addText(text, base: folder)).rules;
      attributes.rules.insertAll(attributes.rules.length - _infoRules, rules);
    }
    return attributes;
  }

  /// The .gitattributes of [folder] ("" = root) on disk.
  String? readAttributes(String folder) {
    final file = File(p.join(root, folder, '.gitattributes'));
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  /// Only the repository's own config: what the app sees on every device.
  GitConfig _localConfig() {
    final file = File(p.join(gitDir, 'config'));
    return file.existsSync() ? GitConfig.parse(file.readAsStringSync()) : GitConfig.empty;
  }

  String? filterName(String path) => ContentFilters.driverName(_attributesFor(path).forPath(path));

  /// [raw], a file at [path], as git stores it: our filter's clean step, then line endings.
  Uint8List toGit(String path, Uint8List raw) {
    final attributes = _attributesFor(path);
    final driver = ContentFilters.driverName(attributes.forPath(path));
    var data = raw;
    if (driver != null) {
      final installed = filter;
      if (installed != null && installed.name == driver) {
        data = _run(path, () => installed.clean(raw));
      } else if (requiredFilters.contains(driver)) {
        throw GitFilterUnavailable(driver);
      }
    }
    return toStorage(data, attributes.conversionFor(path, data));
  }

  /// [stored], a blob for [path], as written to the folder: line endings, then smudge. Every
  /// blob is smudged (the filter passes through what it doesn't recognise), so a file stays
  /// readable after its attributes changed.
  Uint8List toWorkTree(String path, Uint8List stored) =>
      smudge(path, toWorkingTree(stored, _attributesFor(path).conversionFor(path, stored)));

  Uint8List smudge(String path, Uint8List data) {
    final installed = filter;
    return installed == null ? data : _run(path, () => installed.smudge(data));
  }

  /// [stored], a blob for [path] with no file here to read, as its attributes store it now:
  /// encrypted or not, like the files around it. Line endings stay as they are.
  Uint8List restore(String path, Uint8List stored) {
    final installed = filter;
    if (installed == null) return stored;
    final data = smudge(path, stored);
    return filterName(path) == installed.name ? _run(path, () => installed.clean(data)) : data;
  }

  Uint8List _run(String path, Uint8List Function() body) {
    try {
      return body();
    } on GitException {
      rethrow;
    } on Exception catch (e) {
      throw GitFilterFailed(path, e.toString());
    }
  }

  /// Refuses a tree whose .gitattributes needs a filter that isn't installed (an encrypted
  /// vault without its key): nothing would be decrypted.
  void ensureFilters(Repository git, FlatTree tree) {
    for (final entry in tree.values) {
      if (!entry.isFile || p.posix.basename(entry.path) != '.gitattributes') continue;
      final text = utf8.decode(git.objects.readTyped<Blob>(entry.id).content, allowMalformed: true);
      for (final name in filterNames(text)) {
        if (requiredFilters.contains(name) && filter?.name != name) throw GitFilterUnavailable(name);
      }
    }
  }

  /// Every filter driver named anywhere in a .gitattributes.
  static Set<String> filterNames(String text) => {
        for (final line in LineSplitter.split(text))
          for (final token in line.split(RegExp(r'[ \t]+')))
            if (token.startsWith('filter=')) token.substring('filter='.length),
      };

  /// Ignore rules: built-in, `.git/info/exclude`, the root .gitignore. The scan adds nested
  /// ones as it walks (deeper and later rules win).
  IgnoreRules ignoreRules() => IgnoreRules()
    ..addText(builtInIgnores.join('\n'))
    ..addFile(p.join(gitDir, 'info', 'exclude'))
    ..addFile(p.join(root, '.gitignore'));

  /// What the stat cache depends on besides the files: the filter and every attributes file.
  /// [folders] are where .gitattributes files are (or were).
  Map<String, Object?> cacheKey(Iterable<String> folders) {
    final config = _localConfig();
    return {
      'filter': filter?.identity,
      'info': _hash(File(p.join(gitDir, 'info', 'attributes'))),
      'eol': '${config['core.autocrlf']}|${config['core.eol']}',
      'attributes': {for (final f in folders) f: _hash(File(p.join(root, f, '.gitattributes')))},
    };
  }

  static String? _hash(File file) => file.existsSync() ? sha1.convert(file.readAsBytesSync()).toString() : null;

  static String? hashText(String? text) => text == null ? null : sha1.convert(utf8.encode(text)).toString();
}
