// The git-crypt clean/smudge filter and the .gitattributes block that turns it on. Encryption from
// `git_crypt`, byte-identical with git-crypt.
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';

import 'git_types.dart';

final class GitCryptFilter implements GitFilter {
  const GitCryptFilter(this.key);
  final GitCryptKey key;

  @override
  String get name => 'git-crypt';

  /// The key's fingerprint: another key re-hashes every file.
  @override
  String get identity => 'git-crypt:${key.fingerprint}';

  @override
  Uint8List clean(Uint8List data) => GitCrypt.encrypt(data, key);

  /// Plain data passes through (like `git-crypt smudge`); a wrong key or a changed file throws.
  @override
  Uint8List smudge(Uint8List data) => GitCrypt.decrypt(data, key);

  /// What the app writes into .gitattributes when it turns encryption on: everything, except
  /// the two files git needs to read before it can decrypt anything, and PDFs (a save on a PDF
  /// is an update appended: a small delta in git, unencrypted; docs/formats/PDF.md).
  static const attributeLines = [
    '* filter=git-crypt diff=git-crypt',
    '.gitattributes !filter !diff',
    '.gitignore !filter !diff',
    ...pdfLines,
  ];

  /// The lines leaving PDFs unencrypted.
  static const pdfLines = ['*.pdf !filter !diff', '*.PDF !filter !diff'];
  static const _marker = '# Note Duo: encrypt the whole vault with git-crypt';

  /// .gitattributes with Note Duo's block added (at the end: later lines win).
  static String attributesAdding(String? existing) {
    var text = _removingBlock(existing ?? '').trim();
    if (text.isNotEmpty) text += '\n\n';
    return '$text${[_marker, ...attributeLines].join('\n')}\n';
  }

  /// .gitattributes sending nothing through git-crypt: without Note Duo's block, and without the
  /// rules others wrote (by hand, for the git-crypt tool), whose other attributes stay. Null when
  /// nothing else is left.
  static String? attributesRemovingFrom(String existing) {
    final lines = [for (final line in _removingBlock(existing).split('\n')) ?_withoutGitCrypt(line)];
    final text = lines.join('\n').trim();
    return text.isEmpty ? null : '$text\n';
  }

  static final _cryptAttribute = RegExp(r'[ \t]+(?:filter|diff)=git-crypt(?=\s|$)');
  static final _patternAlone = RegExp(r'^\s*(?:"(?:[^"\\]|\\.)*"|\S+)\s*$');

  /// A line without its git-crypt attributes; null when it had no others.
  static String? _withoutGitCrypt(String line) {
    if (line.trimLeft().startsWith('#')) return line;
    final rest = line.replaceAll(_cryptAttribute, '');
    return rest != line && _patternAlone.hasMatch(rest) ? null : rest;
  }

  static String _removingBlock(String text) {
    final ours = {_marker, ...attributeLines};
    return text
        .split('\n')
        .where((line) => !ours.contains(line.trim()))
        .join('\n')
        .replaceAll('\n\n\n', '\n\n');
  }

  /// Whether .gitattributes text encrypts PDFs: git-crypt on, and no line leaving `*.pdf` out
  /// (a vault encrypted before PDFs were left out, or by hand).
  static bool encryptsPdfs(String? attributes) =>
      mentionsGitCrypt(attributes) &&
      !attributes!.split(RegExp(r'\r\n|\n|\r')).any((line) {
        final parts = line.trim().split(RegExp(r'\s+'));
        return parts.first.toLowerCase() == '*.pdf' && parts.skip(1).any((a) => a == '!filter' || a == '-filter');
      });

  /// .gitattributes with PDFs left out of encryption ([pdfLines] at the end: later lines win).
  static String attributesKeepingPdfsPlain(String existing) {
    final text = existing.trimRight(), lines = text.split('\n').map((l) => l.trim()).toSet();
    final missing = [for (final line in pdfLines) if (!lines.contains(line)) line];
    return missing.isEmpty ? existing : '$text\n${missing.join('\n')}\n';
  }

  /// Whether .gitattributes text sends any file through git-crypt.
  static bool mentionsGitCrypt(String? attributes) =>
      attributes != null &&
      attributes
          .split(_lineEnd)
          .any((line) => !line.trimLeft().startsWith('#') && line.split(_blanks).contains('filter=git-crypt'));

  static final _lineEnd = RegExp(r'\r\n|[\n\r\v\f\u0085\u2028\u2029]');
  static final _blanks = RegExp(r'[ \t]+');
}
