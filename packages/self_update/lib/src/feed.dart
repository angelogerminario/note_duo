import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'failure.dart';

/// The newest version for one kind of computer, as its feed tells it.
final class UpdateRelease {
  const UpdateRelease({
    required this.target,
    required this.version,
    required this.build,
    required this.notes,
    required this.url,
    required this.size,
    required this.sha256,
  });

  /// Reads [json], refusing whatever isn't as the release script writes it.
  factory UpdateRelease.fromJson(Object? json, {bool local = false}) {
    if (json is! Map || json['for'] != purpose) throw const UpdateFailure('The feed is not an update feed.');
    String text(String key, RegExp form) => switch (json[key]) {
      final String s when form.hasMatch(s) => s,
      _ => throw UpdateFailure('The feed has no usable "$key".'),
    };
    final url = Uri.tryParse(text('url', RegExp(r'^\S+$')));
    if (url == null || !mayDownload(url, local: local)) {
      throw const UpdateFailure('The feed names an address that isn’t secure.');
    }
    final size = json['size'];
    if (size is! int || size <= 0 || size > largest) {
      throw const UpdateFailure('The feed has no usable "size".');
    }
    return UpdateRelease(
      target: text('target', _target),
      version: text('version', _version),
      build: text('build', _build),
      notes: json['notes'] is String ? json['notes'] as String : '',
      url: url,
      size: size,
      sha256: text('sha256', RegExp(r'^[0-9a-f]{64}$')),
    );
  }

  /// Says what the signature is for: the key signs the Mac's archives and feed too, and none of
  /// those can be taken for this.
  static const purpose = 'Note Duo update for Windows and Linux';

  /// Larger than any version will be: 1 GB.
  static const largest = 1 << 30;

  static final _target = RegExp(r'^((windows|linux)-(x64|arm64)|android-arm64)$');
  static final _version = RegExp(r'^\d{1,4}(\.\d{1,4}){1,3}$');
  static final _build = RegExp(r'^\d{12}$');

  static bool isTarget(String text) => _target.hasMatch(text);
  static bool isVersion(String text) => _version.hasMatch(text);
  static bool isBuild(String text) => _build.hasMatch(text);

  /// `linux-x64`: the system and processor the archive, or Android's APK, is for.
  final String target;

  /// `0.2.0`, and its build number: the UTC time it was built, `yyyyMMddHHmm`.
  final String version, build;

  /// What's new, a `- ` line each.
  final String notes;
  final Uri url;
  final int size;
  final String sha256;

  Map<String, Object?> toJson() => {
    'for': purpose,
    'target': target,
    'version': version,
    'build': build,
    'notes': notes,
    'url': '$url',
    'size': size,
    'sha256': sha256,
  };
}

/// Whether an update may come from [url]: https only. [local]: an update being tried
/// (scripts/update-test-desktop.sh) comes from this computer.
bool mayDownload(Uri url, {bool local = false}) {
  if (url.host.isEmpty || url.userInfo.isNotEmpty) return false;
  if (url.scheme == 'https') return true;
  return local && url.scheme == 'http' && const {'localhost', '127.0.0.1'}.contains(url.host);
}

/// The release in the feed [bytes], once [publicKey] (base64) has signed it.
///
/// The feed is `{"signed": "<the release's JSON as text>", "signature": "<base64>"}`: the signature is
/// a plain Ed25519 one over that text's UTF-8 bytes, as Sparkle's `sign_update -p` makes it for a file.
Future<UpdateRelease> readFeed(
  List<int> bytes, {
  required String publicKey,
  required String target,
  bool local = false,
}) async {
  final Object? feed;
  try {
    feed = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const UpdateFailure('The feed can’t be read.');
  }
  if (feed case {'signed': final String signed, 'signature': final String signature}) {
    if (!await isSigned(utf8.encode(signed), signature: signature, publicKey: publicKey)) {
      throw const UpdateFailure('The feed’s signature is wrong.');
    }
    final UpdateRelease release;
    try {
      release = UpdateRelease.fromJson(jsonDecode(signed), local: local);
    } on FormatException {
      throw const UpdateFailure('The feed can’t be read.');
    }
    if (release.target != target) throw UpdateFailure('The feed is for ${release.target}, not $target.');
    return release;
  }
  throw const UpdateFailure('The feed isn’t signed.');
}

/// Whether [publicKey] signed [message]; both in base64, as Sparkle writes them.
Future<bool> isSigned(List<int> message, {required String signature, required String publicKey}) async {
  final List<int> sign, key;
  try {
    sign = base64.decode(signature.trim());
    key = base64.decode(publicKey);
  } on FormatException {
    return false;
  }
  if (sign.length != 64 || key.length != 32) return false;
  return DartEd25519().verify(
    message,
    signature: Signature(sign, publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)),
  );
}

/// The feed's file: a release's text as it was [signed].
String feedText({required String signed, required String signature}) =>
    '${const JsonEncoder.withIndent('  ').convert({'signed': signed, 'signature': signature.trim()})}\n';
