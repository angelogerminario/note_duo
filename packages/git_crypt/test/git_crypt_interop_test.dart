// Against the real `git-crypt` binary (Homebrew), in throwaway repositories. Skipped when it
// isn't installed.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:test/test.dart';

final _hasGitCrypt = Process.runSync('which', ['git-crypt']).exitCode == 0;

Future<Uint8List> _pipe(Directory repo, List<String> args, List<int> input) async {
  final process = await Process.start('git-crypt', args, workingDirectory: repo.path);
  final output = BytesBuilder(copy: false);
  final done = process.stdout.forEach(output.add);
  final errors = process.stderr.drain<void>();
  process.stdin.add(input);
  await process.stdin.close();
  await done;
  await errors;
  final code = await process.exitCode;
  if (code != 0) throw StateError('git-crypt ${args.join(' ')} exited $code');
  return output.takeBytes();
}

Future<Directory> _repo({GitCryptKey? key, List<String> init = const []}) async {
  final dir = await Directory.systemTemp.createTemp('git_crypt_interop');
  addTearDown(() => dir.delete(recursive: true));
  await Process.run('git', ['init', '-q'], workingDirectory: dir.path);
  if (key != null) {
    final keys = Directory('${dir.path}/.git/git-crypt/keys')..createSync(recursive: true);
    File('${keys.path}/default').writeAsBytesSync(key.keyFile);
  } else {
    final result = await Process.run('git-crypt', ['init', ...init], workingDirectory: dir.path);
    if (result.exitCode != 0) throw StateError('git-crypt init: ${result.stderr}');
  }
  return dir;
}

void main() {
  group('real git-crypt', skip: _hasGitCrypt ? false : 'git-crypt is not installed', () {
    test('a key made here works in git-crypt, both ways (a phrase key too)', () async {
      final r = Random(3);
      for (final key in [GitCryptKey.generate(), RecoveryPhrase.generate().key]) {
        final repo = await _repo(key: key);
        for (final length in [0, 1, 16, 1000, 70000]) {
          final plain = Uint8List.fromList([for (var i = 0; i < length; i++) r.nextInt(256)]);
          final theirs = await _pipe(repo, ['clean'], plain);
          expect(GitCrypt.encrypt(plain, key), theirs, reason: '$length bytes');
          expect(await _pipe(repo, ['smudge'], GitCrypt.encrypt(plain, key)), plain);
        }
      }
    });

    test('a key git-crypt made reads and writes back byte for byte', () async {
      final repo = await _repo();
      final file = File('${repo.path}/.git/git-crypt/keys/default').readAsBytesSync();
      final key = GitCryptKey.fromKeyFile(file);
      expect(key.keyFile, file);
      final exported = '${repo.path}/exported';
      await Process.run('git-crypt', ['export-key', exported], workingDirectory: repo.path);
      expect(GitCryptKey.fromKeyFile(File(exported).readAsBytesSync()), key);
    });

    test('a named key is refused with its name', () async {
      final repo = await _repo(init: ['-k', 'work']);
      final file = File('${repo.path}/.git/git-crypt/keys/work').readAsBytesSync();
      expect(() => GitCryptKey.fromKeyFile(file),
          throwsA(const GitCryptKeyFileException(KeyFileProblem.namedKey, keyName: 'work')));
    });
  });
}
