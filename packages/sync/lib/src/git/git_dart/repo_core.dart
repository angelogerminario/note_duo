// What every operation on one working copy shares: the git_dart repository, our rules and
// work tree, the branch, and moving it.
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart';

import '../git_types.dart';
import 'flat_tree.dart';
import 'git_rules.dart';
import 'work_tree.dart';

/// GitHub refuses a push with a file larger than this; other hosts don't say.
int? largestFile(String url) => Uri.tryParse(url)?.host == 'github.com' ? 100 << 20 : null;

final class RepoCore {
  /// [refuses]: the names the disk can't hold ([WorkTree.refuses]). [largest]: the largest file
  /// an address takes ([largestFile]; tests give a small one).
  RepoCore(this.git, this.folder,
      {bool Function(String path)? refuses, int? Function(String url) largest = largestFile})
      : rules = GitRules(folder, git.gitDirectory) {
    tree = WorkTree(git, rules, refuses: refuses, largest: () {
      final origin = git.remotes.named('origin');
      return origin == null ? null : largest(origin.pushUrl);
    });
  }

  final Repository git;
  final String folder;
  final GitRules rules;
  late final WorkTree tree;

  /// The branch HEAD is on ("main").
  String get branch {
    final ref = git.refs.currentBranch ?? 'refs/heads/main';
    return ref.startsWith('refs/heads/') ? ref.substring('refs/heads/'.length) : ref;
  }

  String get trackingRef => 'refs/remotes/origin/$branch';
  ObjectId? get head => git.refs.resolve('refs/heads/$branch');
  ObjectId? get remoteHead => git.refs.resolve(trackingRef);
  FlatTree headTree() => flattenCommit(git, head);

  Uint8List stored(ObjectId blob) => git.objects.readTyped<Blob>(blob).content;

  /// Points the branch at [id] and writes `.git/index` to match ([known]: stats of files
  /// whose content equals their blob).
  void moveBranch(ObjectId id, String reason, [Map<String, FileStatKey> known = const {}]) {
    git.refs.write('refs/heads/$branch', id, reflogMessage: reason);
    tree.writeIndex(flattenCommit(git, id), known);
  }

  /// A commit object for [files]; the branch doesn't move.
  ObjectId writeCommit(FlatTree files, List<ObjectId> parents, String message, GitAuthor author) => git.commitTree(
        tree: writeFlatTree(git, files),
        message: message,
        author: identity(author),
        parents: parents,
        updateHead: false,
        sign: false,
      );

  static Identity identity(GitAuthor author, [DateTime? at]) {
    final now = at ?? DateTime.now();
    final offset = now.timeZoneOffset;
    final minutes = offset.inMinutes.abs();
    final zone = '${offset.isNegative ? '-' : '+'}'
        '${(minutes ~/ 60).toString().padLeft(2, '0')}${(minutes % 60).toString().padLeft(2, '0')}';
    return Identity(
        name: author.name, email: author.email, seconds: now.millisecondsSinceEpoch ~/ 1000, timezone: zone);
  }
}
