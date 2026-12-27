import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'failure.dart';
import 'feed.dart';

/// Fetches the feed and the archives: https only, every redirect too.
final class Downloader {
  Downloader({this.local = false, this.patience = const Duration(seconds: 60)});

  /// An update being tried from this computer ([mayDownload]).
  final bool local;

  /// How long a server may say nothing.
  final Duration patience;

  HttpClient? _client;
  bool _cancelled = false;

  /// Stops what runs: it ends with a [DownloadCancelled].
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  /// The feed at [url], 1 MB at most.
  Future<Uint8List> feed(Uri url) => _open(url, (response) async {
    final bytes = BytesBuilder(copy: false);
    await for (final piece in response.timeout(patience)) {
      bytes.add(piece);
      if (bytes.length > 1 << 20) throw const UpdateFailure('The feed is too big.');
    }
    return bytes.takeBytes();
  });

  /// [release]'s archive into [file], a new one: exactly its size, never a byte more.
  Future<void> archive(UpdateRelease release, File file, {void Function(int received)? onReceived}) =>
      _open(release.url, (response) async {
        if (response.contentLength >= 0 && response.contentLength != release.size) {
          throw const UpdateFailure('The download has the wrong size.');
        }
        file.createSync(exclusive: true);
        final out = await file.open(mode: FileMode.writeOnly);
        try {
          var received = 0;
          await for (final piece in response.timeout(patience)) {
            received += piece.length;
            if (received > release.size) throw const UpdateFailure('The download has the wrong size.');
            await out.writeFrom(piece);
            onReceived?.call(received);
          }
          if (received != release.size) throw const UpdateFailure('The download has the wrong size.');
        } finally {
          await out.close();
        }
      });

  Future<T> _open<T>(Uri url, Future<T> Function(HttpClientResponse response) read) async {
    if (_cancelled) throw const DownloadCancelled();
    if (!mayDownload(url, local: local)) throw const UpdateFailure('The address isn’t secure.');
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..autoUncompress = false
      ..userAgent = 'NoteDuo';
    try {
      var at = url;
      late HttpClientResponse response;
      for (var hop = 0; ; hop++) {
        final request = await client.getUrl(at).timeout(patience);
        request.followRedirects = false;
        response = await request.close().timeout(patience);
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) || location == null) break;
        if (hop == 5) throw const UpdateFailure('The address leads on too many times.');
        at = redirectedTo(at, location, local: local);
        await response.drain<void>().timeout(patience);
      }
      if (response.statusCode != 200) {
        throw UpdateFailure('The server said ${response.statusCode}.', offline: response.statusCode >= 500);
      }
      return await read(response);
    } on Object catch (e) {
      if (_cancelled) throw const DownloadCancelled();
      switch (e) {
        case TimeoutException():
          throw const UpdateFailure('The server took too long.', offline: true);
        case SocketException():
          throw UpdateFailure('No connection to the server (${e.message}).', offline: true);
        case HandshakeException():
          throw UpdateFailure('The server’s connection isn’t secure (${e.message}).');
        case HttpException():
          throw UpdateFailure('The connection was lost (${e.message}).', offline: true);
        case FormatException():
          throw const UpdateFailure('The address leads to one that can’t be read.');
        default:
          rethrow;
      }
    } finally {
      client.close(force: true);
    }
  }
}

final class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Where [location] leads from [at]; https stays https.
Uri redirectedTo(Uri at, String location, {bool local = false}) {
  final next = at.resolve(location);
  if (!mayDownload(next, local: local && at.scheme == 'http')) {
    throw const UpdateFailure('The address leads to one that isn’t secure.');
  }
  return next;
}

/// The SHA-256 of [file], read in pieces.
String sha256Of(File file) {
  final result = _Kept();
  final into = sha256.startChunkedConversion(result);
  final open = file.openSync();
  try {
    while (true) {
      final piece = open.readSync(1 << 20);
      if (piece.isEmpty) break;
      into.add(piece);
    }
  } finally {
    open.closeSync();
  }
  into.close();
  return '${result.digest}';
}

final class _Kept implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}
