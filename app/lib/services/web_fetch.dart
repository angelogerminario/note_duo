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

/// Where an answer's [location] leads from [at]: never from https to http (Dart's own client follows that).
Uri redirected(Uri at, String location, {required bool secureOnly}) {
  final next = at.resolve(location);
  final secure = next.scheme == 'https' || (!secureOnly && at.scheme == 'http' && next.scheme == 'http');
  if (!secure) throw const WebFetchFailure('The link leads to an address that isn’t secure.');
  return next;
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
    var at = uri;
    late HttpClientResponse response;
    for (var hop = 0; ; hop++) {
      final request = await client.getUrl(at).timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, accept);
      response = await request.close().timeout(const Duration(seconds: 20));
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) || location == null) break;
      if (hop == 5) throw const WebFetchFailure('The link leads on too many times.');
      at = redirected(at, location, secureOnly: secureOnly);
      await response.drain<void>().timeout(const Duration(seconds: 20));
    }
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
  } on FormatException {
    throw const WebFetchFailure('The link leads to an address that can’t be read.');
  } finally {
    client.close(force: true);
  }
}
