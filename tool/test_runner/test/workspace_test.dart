import 'dart:io';

import 'package:test/test.dart';
import 'package:test_runner/test_runner.dart';

void main() {
  late Directory root;

  void write(String path, String text) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync('workspace');
    write('pubspec.yaml', 'name: ws\nworkspace:\n  - app\n  - packages/vault\n  - packages/sync\n');
    write('app/pubspec.yaml', 'name: note_duo\ndependencies:\n  flutter:\n    sdk: flutter\n  sync:\n');
    write('packages/vault/pubspec.yaml', 'name: vault\n');
    write('packages/sync/pubspec.yaml', 'name: sync\ndependencies:\n  vault:\n  crypto: ^3.0.0\n');
    write('packages/vault/lib/vault.dart', '');
    write('packages/vault/test/vault_test.dart', '');
    write('packages/sync/test/sync_test.dart', '');
    write('packages/sync/build/junk.dart', '');
    write('packages/sync/.dart_tool/junk.dart', '');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('members, which are Flutter, which workspace packages each names', () {
    final workspace = Workspace(root.path);
    expect(
      [for (final m in workspace.members) (m.folder, m.name, m.isFlutter)],
      [('app', 'note_duo', true), ('packages/vault', 'vault', false), ('packages/sync', 'sync', false)],
    );
    expect(
      [for (final m in workspace.members) m.uses],
      [
        {'sync'},
        <String>{},
        {'vault'},
      ],
    );
    expect(workspace.testsOf(workspace.members.last), ['packages/sync/test/sync_test.dart']);
  });

  test("a package's inputs: its files and the libraries it uses, no build folders", () {
    final workspace = Workspace(root.path);
    expect(
      workspace.inputsOf(workspace.members.last),
      containsAll(['packages/sync/test/sync_test.dart', 'packages/vault/lib/vault.dart', 'pubspec.lock']),
    );
    expect(workspace.inputsOf(workspace.members.last), isNot(contains('packages/sync/build/junk.dart')));
    expect(
      workspace.inputsOf(workspace.members.last),
      isNot(contains('packages/vault/test/vault_test.dart')),
    );
  });

  test('a stamp changes with a file, the same text gives the same stamp', () {
    final stamp = Workspace(root.path).stamp(['packages/vault/lib/vault.dart', 'missing.dart']);
    expect(Workspace(root.path).stamp(['missing.dart', 'packages/vault/lib/vault.dart']), stamp);
    write('packages/vault/lib/vault.dart', '// changed');
    expect(Workspace(root.path).stamp(['packages/vault/lib/vault.dart', 'missing.dart']), isNot(stamp));
  });
}
