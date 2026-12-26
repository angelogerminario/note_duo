import 'dart:io';

import 'workspace.dart';

/// A command among the checks: a package's `dart test`, the analyzer, the layer check.
class Check {
  Check(this.name, this.folder, this.command, this.inputs);

  factory Check.package(Workspace workspace, Member member, {String? named}) =>
      Check(member.name, member.folder, [
        'dart',
        'test',
        '--reporter',
        'failures-only',
        if (named != null) ...['--plain-name', named],
      ], workspace.inputsOf(member));

  final String name;

  /// Where it runs, relative to the workspace.
  final String folder;
  final List<String> command;

  /// The files that decide whether it must run again.
  final Set<String> inputs;

  /// Its output when it failed, else null; and its last line.
  Future<({String? failure, String last, int ms})> run(Workspace workspace) async {
    final watch = Stopwatch()..start();
    final result = await Process.run(
      '${workspace.flutterRoot}/bin/${command.first}',
      command.skip(1).toList(),
      workingDirectory: '${workspace.root}/$folder',
    );
    final output = '${result.stdout}${result.stderr}'.trim();
    final last = output.split('\n').last.replaceFirst(RegExp(r'^[0-9:]+ '), '');
    return (failure: result.exitCode == 0 ? null : output, last: last, ms: watch.elapsedMilliseconds);
  }
}
