import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Downloads what is at an address (`fetchWeb`); tests put their own pages here.
typedef WebFetch = Future<Uint8List> Function(Uri uri);

/// The app's downloads that are one file (a theme by its link, a theme's fonts): [fetchWeb].
final webFetchProvider = Provider<WebFetch>((ref) => fetchWeb);

/// Why a download failed, in words.
final class WebFetchFailure implements Exception {
  const WebFetchFailure(this.message, {this.status});
  final String message;

  /// The server's answer when it refused (404 …); null when it wasn't reached.
  final int? status;

  @override
  String toString() => message;
}

/// [uri]'s bytes over the network: https only (http too without [secureOnly]: a calendar feed),
/// 20 seconds to answer and 30 to send, [maxBytes] at most (20 MB); anything else a
/// [WebFetchFailure] in words. [accept] is the kind of file asked for (`Accept`).
Future<Uint8List> fetchWeb(
  Uri uri, {
  String accept = '*/*',
  int maxBytes = 20 << 20,
  bool secureOnly = true,
}) async {
  if (uri.scheme != 'https' && (secureOnly || uri.scheme != 'http')) {
    throw const WebFetchFailure('Only https:// addresses can be downloaded.');
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'NoteDuo';
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 20));
    request.headers.set(HttpHeaders.acceptHeader, accept);
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WebFetchFailure(
        response.statusCode == 404
            ? 'The link wasn’t found (404).'
            : 'The server said ${response.statusCode}.',
        status: response.statusCode,
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw WebFetchFailure('It is too big (over ${maxBytes >> 20} MB).');
      }
    }
    return bytes.takeBytes();
  } on WebFetchFailure {
    rethrow;
  } on TimeoutException {
    throw const WebFetchFailure('The server took too long.');
  } on SocketException {
    throw const WebFetchFailure('No connection to the server.');
  } on HandshakeException {
    throw const WebFetchFailure('The server’s connection isn’t secure.');
  } on HttpException catch (e) {
    throw WebFetchFailure(e.message);
  } finally {
    client.close(force: true);
  }
}
