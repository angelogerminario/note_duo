// The release scripts' part for Windows and Linux (scripts/finish-bundle.sh, package-windows.sh):
//   mark <folder> <version> <build> <target> [--packaged]  writes the packed app's data/package.json
//   feed <archive> <notes.md> <url> <out.json>             the feed's text, to be signed
//   apk <file> <version> <code> <notes.md> <url> <out.json>  the same for Android's app
//   seal <text.json> <signature> <public key> <out.json>   the feed, once the signature is right
//   ready <folder>                                         whether an installed app can update itself
//   print <archive> <what>                                 version, build or target of a packed app
import 'dart:convert';
import 'dart:io';

import 'package:self_update/self_update.dart';

Future<void> main(List<String> args) async {
  try {
    switch (args) {
      case ['mark', final folder, final version, final build, final target, ...final more]:
        markPackage(
          _clean(folder),
          version: version,
          build: build,
          target: target,
          packaged: more.contains('--packaged'),
        );
      case ['feed', final archive, final notes, final url, final out]:
        final text = await _apart(
          (scratch) => releaseText(
            File(archive),
            notes: File(notes).readAsStringSync(),
            url: Uri.parse(url),
            scratch: scratch,
          ),
        );
        File(out).writeAsStringSync(text);
      case ['apk', final apk, final version, final code, final notes, final url, final out]:
        File(out).writeAsStringSync(
          apkReleaseText(
            File(apk),
            version: version,
            code: int.parse(code),
            notes: File(notes).readAsStringSync(),
            url: Uri.parse(url),
          ),
        );
      case ['seal', final text, final signature, final key, final out]:
        final signed = File(text).readAsStringSync();
        final feed = feedText(signed: signed, signature: signature);
        final release = UpdateRelease.fromJson(jsonDecode(signed), local: true);
        await readFeed(utf8.encode(feed), publicKey: key, target: release.target, local: true);
        File(out).writeAsStringSync(feed);
      case ['print', final archive, 'version' || 'build' || 'target']:
        final info = await _apart((scratch) => unpackUpdate(File(archive), scratch));
        stdout.writeln(info.toJson()[args.last]);
      case ['ready', final folder]:
        final app = InstalledApp.of('${_clean(folder)}/x');
        if (app == null) throw const UpdateFailure('No app is there.');
        if (!app.replaceable()) {
          throw UpdateFailure('It can’t update itself: ${app.info.packaged ? app.place : app.strangers()}');
        }
        stdout.writeln('${app.info.version} updates itself, in ${app.place}');
      default:
        stderr.writeln('See the top of tool/release.dart.');
        exitCode = 2;
    }
  } on UpdateFailure catch (e) {
    stderr.writeln('release: $e');
    exitCode = 1;
  }
}

String _clean(String folder) => folder.endsWith('/') ? folder.substring(0, folder.length - 1) : folder;

/// [work] with a folder of its own to unpack into, gone afterwards.
Future<T> _apart<T>(Future<T> Function(Directory scratch) work) async {
  final temp = Directory.systemTemp.createTempSync('note-duo-release-');
  try {
    return await work(Directory('${temp.path}/app'));
  } finally {
    temp.deleteSync(recursive: true);
  }
}
