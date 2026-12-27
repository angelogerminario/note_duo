// A made-up app of a few files, a key made for each test, and a server on this computer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:self_update/self_update.dart';
import 'package:self_update/src/download.dart' show sha256Of;
import 'package:test/test.dart';

/// This system's own, so Windows tries its way for real; the Mac stands in for Linux.
final target = Platform.isWindows ? 'windows-x64' : 'linux-x64';
final _exe = Platform.isWindows ? '.exe' : '';
const oldBuild = '202601010000', newBuild = '202601020000';

Directory tempFolder() {
  // Links resolved: the Mac's temp folder is behind one.
  final folder = Directory(Directory.systemTemp.createTempSync('self_update_').resolveSymbolicLinksSync());
  addTearDown(() async {
    // Windows keeps a program's file for a moment after it ended.
    for (var i = 0; ; i++) {
      try {
        return folder.deleteSync(recursive: true);
      } on FileSystemException {
        if (i == 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  });
  return folder;
}

/// The names in [folder].
Set<String> namesIn(Directory folder) => {
  for (final entry in folder.listSync()) entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty),
};

final class TestKey {
  TestKey._(this._pair, this.public);

  static Future<TestKey> make() async {
    final pair = await DartEd25519().newKeyPair();
    return TestKey._(pair, base64.encode((await pair.extractPublicKey()).bytes));
  }

  final SimpleKeyPair _pair;
  final String public;

  Future<List<int>> seed() => _pair.extractPrivateKeyBytes();

  Future<String> sign(String text) async =>
      base64.encode((await DartEd25519().sign(utf8.encode(text), keyPair: _pair)).bytes);

  Future<List<int>> feed(Object? release) async {
    final text = release is String ? release : jsonEncode(release);
    return utf8.encode(feedText(signed: text, signature: await sign(text)));
  }
}

/// A packed app at [path]; [program] and [helper] are files to use for its two programs.
InstalledApp makeApp(
  String path, {
  String build = oldBuild,
  String version = '0.1.0',
  File? program,
  File? helper,
  bool packaged = false,
  Map<String, String> more = const {},
}) {
  final files = {'data/icon.png': 'icon $build', 'lib/libapp.so': 'code $build', ...more};
  for (final MapEntry(key: name, value: text) in files.entries) {
    File('$path/$name')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  for (final (name, file) in [('note_duo$_exe', program), ('note_duo_update$_exe', helper)]) {
    // A copy onto a file that is there keeps that one's mode on Linux.
    if (File('$path/$name').existsSync()) File('$path/$name').deleteSync();
    if (file != null) {
      file.copySync('$path/$name');
    } else {
      File('$path/$name').writeAsStringSync('$name $build');
    }
  }
  final info = markPackage(path, version: version, build: build, target: target, packaged: packaged);
  return InstalledApp(path, info);
}

/// [app]'s folder as the .tar.gz the Linux script makes.
File tarOf(InstalledApp app, String into) {
  final folder = Directory(app.folder);
  final name = app.folder.split('/').last;
  // Not Git's tar, which takes `C:` for another computer.
  final tar = Platform.isWindows ? '${Platform.environment['SystemRoot']}/System32/tar.exe' : 'tar';
  final done = Process.runSync(tar, ['-czf', into, '-C', folder.parent.path, name], environment: _noMacFiles);
  if (done.exitCode != 0) throw StateError('tar: ${done.stderr}');
  return File(into);
}

// The Mac's tar would add its own files.
const _noMacFiles = {'COPYFILE_DISABLE': '1'};

/// A .tar.gz with just these [entries], as no honest tool writes it. The headers are written here: the
/// package's writer has its own ideas of a good name.
File hostileTar(String into, List<Entry> entries) {
  final out = BytesBuilder();
  for (final (:name, :text, :type, :linkTo) in entries) {
    final header = Uint8List(512), bytes = utf8.encode(text);
    void put(int at, String value) => header.setAll(at, utf8.encode(value));
    put(0, name);
    put(100, '0000755\x00');
    put(108, '0000000\x00');
    put(116, '0000000\x00');
    put(124, '${bytes.length.toRadixString(8).padLeft(11, '0')}\x00');
    put(136, '00000000000\x00');
    put(148, '        ');
    put(156, type);
    put(157, linkTo);
    put(257, 'ustar\x0000');
    final sum = header.fold(0, (sum, byte) => sum + byte);
    put(148, '${sum.toRadixString(8).padLeft(6, '0')}\x00 ');
    out
      ..add(header)
      ..add(bytes)
      ..add(Uint8List(-bytes.length % 512));
  }
  out.add(Uint8List(1024));
  return File(into)..writeAsBytesSync(gzip.encode(out.takeBytes()));
}

typedef Entry = ({String name, String text, String type, String linkTo});

Entry entry(String name, {String text = 'x', String type = '0', String linkTo = ''}) =>
    (name: name, text: text, type: type, linkTo: linkTo);

UpdateRelease releaseOf(
  File archive,
  Uri url, {
  String build = newBuild,
  String version = '0.2.0',
  int? size,
  String? sha256,
}) => UpdateRelease(
  target: target,
  version: version,
  build: build,
  notes: '- Faster search',
  url: url,
  size: size ?? archive.lengthSync(),
  sha256: sha256 ?? sha256Of(archive),
);

/// A web server on this computer with a page per path.
final class Server {
  Server._(this._server) {
    _server.listen((request) async {
      asked.add(request.uri.path);
      final page = pages[request.uri.path];
      try {
        if (page == null) {
          request.response.statusCode = 404;
        } else {
          await page(request.response);
        }
        await request.response.close();
      } on Object {
        // The other side hung up.
      }
    });
  }

  static Future<Server> start() async {
    final server = Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    addTearDown(() => server._server.close(force: true));
    return server;
  }

  final HttpServer _server;
  final asked = <String>[];
  final pages = <String, FutureOr<void> Function(HttpResponse response)>{};

  Uri url(String path) => Uri.parse('http://127.0.0.1:${_server.port}$path');

  void put(String path, List<int> bytes) => pages[path] = (response) {
    response.contentLength = bytes.length;
    response.add(bytes);
  };
}

Matcher refuses(String words) =>
    throwsA(isA<UpdateFailure>().having((e) => e.message, 'message', contains(words)));

/// Compiles [script] (in this package) into [folder].
File compiled(String script, Directory folder) {
  final out = '${folder.path}/${script.split('/').last}.exe';
  final done = Process.runSync(Platform.resolvedExecutable, ['compile', 'exe', script, '-o', out]);
  if (done.exitCode != 0) throw StateError('${done.stdout}${done.stderr}');
  return File(out);
}
