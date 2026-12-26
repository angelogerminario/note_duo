// .gitattributes against real git: `git check-attr` says what each path gets.
@TestOn('mac-os || linux')
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_dart/git_rules.dart';
import 'package:test/test.dart';

const _on = 'filter=git-crypt diff=git-crypt';

/// Folder → text.
final _cases = <String, Map<String, String>>{
  'everything': {'': '* $_on\n.gitattributes !filter !diff\n*.pdf !filter !diff\n'},
  'a macro': {'': '[attr]secret $_on\n* secret\n*.txt -secret\nLog.md !filter\n'},
  'a macro in a macro, unset with a dash': {'': '[attr]a $_on\n[attr]b a -diff\nPrivate/** b\n*.txt -filter\n'},
  'a macro below the root is none': {'': '* $_on\n', 'Private': '[attr]plain !filter\n* plain\n'},
  'names in quotes': {'': '"My Notes/*" $_on\n"a\\"b.md" $_on\n"\\303\\204rger.md" $_on\n"open $_on\n'},
  'classes': {'': 'My[[:space:]]Notes/* $_on\n[[:upper:]]og.md $_on\n[a-c]*.txt $_on\n[!A-Z]*.md $_on\n[]x].md $_on\n'},
  'a folder does not cover its files': {'': '* $_on\nPrivate !filter\nPrivate/ !filter\nMy[ ]Notes !filter\n'},
  'with a slash, from the root': {'': '/Log.md $_on\nPrivate/*.md $_on\nDeep/**/x.md $_on\n**/y.md $_on\nDeep/** diff\n'},
  'stars': {'': 'De**p/x.md $_on\nPrivate/** $_on\n**/Deep/* $_on\nL*g.md $_on\n?.txt $_on\n'},
  'escapes and odd lines': {'': '\\#x.md $_on\n  Log.md   $_on\r\n# * $_on\n!a.txt $_on\nb.txt fil,ter $_on\n[z $_on\n'},
  'folders later win': {'': '* $_on\n', 'Private': '*.md !filter\n', 'Private/In': '* $_on\n'},
  'two values': {'': '* filter=lfs $_on\nLog.md $_on filter=lfs\n'},
};

const _paths = [
  'Log.md', 'log.md', 'a.txt', 'b.txt', 'x.md', ']x.md', '#x.md', 'a"b.md', 'Ärger.md', 'My Notes/One.md', //
  'My Notes/In/Two.md', 'Private/a.md', 'Private/a.txt', 'Private/In/b.md', 'Deep/x.md', 'Deep/a/b/x.md',
  'Deep/y.md', 'a/Deep/z.md', 'Paper.pdf', 'Private/Paper.pdf', 'y.md', '].md', 'open', 'z',
];

void main() {
  test('a line of 2048 bytes or more is left out (git does since 2.39.1)', () {
    final root = Directory.systemTemp.createTempSync('attributes');
    addTearDown(() => root.deleteSync(recursive: true));
    File(p.join(root.path, '.gitattributes')).writeAsStringSync('* $_on\na.txt !filter ${'x' * 2100}\n');
    expect(GitRules(root.path, p.join(root.path, '.git')).filterName('a.txt'), 'git-crypt');
  });

  for (final MapEntry(key: name, value: files) in _cases.entries) {
    test(name, () {
      final root = Directory.systemTemp.createTempSync('attributes');
      addTearDown(() => root.deleteSync(recursive: true));
      Process.runSync('git', ['init', '-q', root.path]);
      files.forEach((folder, text) {
        File(p.join(root.path, folder, '.gitattributes'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
      });
      Process.runSync('git', ['-C', root.path, 'config', 'core.ignorecase', 'false']);
      final said = Process.runSync('git', ['-C', root.path, 'check-attr', '-z', 'filter', '--', ..._paths]);
      final fields = (said.stdout as String).split('\u0000');
      final git = {for (var i = 0; i + 2 < fields.length; i += 3) fields[i]: fields[i + 2]};
      final rules = GitRules(root.path, p.join(root.path, '.git'));
      String ours(String path) => rules.filterName(path) ?? 'none';
      expect(git, hasLength(_paths.length), reason: '${said.stderr}');
      expect({
        for (final path in _paths) path: ours(path),
      }, {
        for (final path in _paths)
          path: switch (git[path]!) { 'unspecified' || 'unset' || 'set' => 'none', final v => v },
      });
    });
  }
}
