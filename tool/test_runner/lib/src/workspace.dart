import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'import_graph.dart';

/// One project of the pub workspace.
class Member {
  Member(this.folder, this.name, {required this.isFlutter, required this.uses});

  /// `packages/vault`, relative to the workspace.
  final String folder;
  final String name;

  /// Its tests need a Flutter engine.
  final bool isFlutter;

  /// The workspace packages its pubspec names.
  final Set<String> uses;
}

/// The workspace on disk: its members, their tests, and the stamps of its files.
class Workspace {
  Workspace(this.root) {
    final pubspecs = <String, String>{
      for (final folder in _memberFolders(File('$root/pubspec.yaml').readAsStringSync()))
        folder: File('$root/$folder/pubspec.yaml').readAsStringSync(),
    };
    final names = {for (final entry in pubspecs.entries) entry.key: _name.firstMatch(entry.value)!.group(1)!};
    for (final MapEntry(key: folder, value: pubspec) in pubspecs.entries) {
      members.add(
        Member(
          folder,
          names[folder]!,
          isFlutter: pubspec.contains('sdk: flutter'),
          uses: {
            for (final other in names.values)
              if (other != names[folder] && RegExp('^  $other:', multiLine: true).hasMatch(pubspec)) other,
          },
        ),
      );
    }
    graph = ImportGraph(root, {for (final member in members) member.name: member.folder});
  }

  static final _name = RegExp(r'^name:\s*(\S+)', multiLine: true);

  final String root;
  final members = <Member>[];
  late final ImportGraph graph;

  final _hashes = <String, String>{};

  static List<String> _memberFolders(String pubspec) => [
    for (final match in RegExp(
      r'^  - (\S+)\s*$',
      multiLine: true,
    ).allMatches(pubspec.split('workspace:').last))
      match.group(1)!,
  ];

  /// Where Flutter is, from pub's own note of it.
  late final String flutterRoot = () {
    final config = jsonDecode(File('$root/.dart_tool/package_config.json').readAsStringSync());
    final uri = (config as Map<String, Object?>)['flutterRoot'] as String?;
    if (uri == null) throw StateError('No Flutter in .dart_tool/package_config.json: run flutter pub get');
    return Uri.parse(uri).toFilePath().replaceFirst(RegExp(r'/$'), '');
  }();

  /// The files under [folder] (none when it isn't there), hidden and build folders left out.
  List<String> filesIn(String folder, {bool Function(String path)? where}) {
    final found = <String>[];
    void list(String relative) {
      final onDisk = Directory('$root/$relative');
      if (!onDisk.existsSync()) return;
      for (final entry in onDisk.listSync(followLinks: false)) {
        final name = entry.path.substring(entry.path.lastIndexOf(Platform.pathSeparator) + 1);
        if (name.startsWith('.') || name == 'build') continue;
        final path = '$relative/$name';
        if (entry is Directory) {
          list(path);
        } else if (where == null || where(path)) {
          found.add(path);
        }
      }
    }

    list(folder);
    return found..sort();
  }

  List<String> testsOf(Member member) =>
      filesIn('${member.folder}/test', where: (path) => path.endsWith('_test.dart'));

  /// One stamp for [files] and what is in them; a file that isn't there counts too.
  String stamp(Iterable<String> files) {
    final parts = [for (final file in files.toSet().toList()..sort()) '$file ${_hash(file)}'];
    return sha1.convert(utf8.encode(parts.join('\n'))).toString();
  }

  String _hash(String file) => _hashes[file] ??= () {
    final onDisk = File('$root/$file');
    return onDisk.existsSync() ? sha1.convert(onDisk.readAsBytesSync()).toString() : '-';
  }();

  /// What every test depends on beside the workspace's own code.
  static const toolchain = ['pubspec.lock', '.flutter-version'];

  /// Everything a pure package's tests may read: the package, and the packages it uses.
  Set<String> inputsOf(Member member) {
    final files = {...toolchain, ...filesIn(member.folder)};
    final seen = {member.name};
    final queue = [...member.uses];
    while (queue.isNotEmpty) {
      final name = queue.removeLast();
      if (!seen.add(name)) continue;
      final other = members.firstWhere((m) => m.name == name);
      files.addAll([...filesIn('${other.folder}/lib'), ...filesIn('${other.folder}/assets')]);
      files.add('${other.folder}/pubspec.yaml');
      queue.addAll(other.uses);
    }
    return files;
  }
}
