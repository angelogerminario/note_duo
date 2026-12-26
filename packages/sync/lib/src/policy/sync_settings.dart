// A git vault's sync settings and repository addresses as people paste them (GitRemoteAddress).
// Settings are per device, so they live inside .git (`.git/noteduo/settings.json`), which never
// syncs.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../git/git_types.dart';

final class GitVaultSettings {
  const GitVaultSettings({
    required this.remoteUrl,
    required this.branch,
    this.accountId,
    required this.authorName,
    required this.authorEmail,
    required this.deviceName,
    this.autoSync = true,
    this.syncOnCellular = true,
    this.checkInterval = 30,
    this.commitDelay = 10,
    this.encryptionKey,
  });

  /// https URL of the repository.
  final String remoteUrl;
  final String branch;

  /// The hosting account whose token is used; null = no token (read-only on most hosts).
  final String? accountId;
  final String authorName;
  final String authorEmail;

  /// Names this device in commits and conflict copies ("iPhone").
  final String deviceName;

  /// Commit and sync on its own (off: only the Sync button does anything).
  final bool autoSync;
  final bool syncOnCellular;

  /// Seconds between checks for remote changes while the app is open (at least 30).
  final int checkInterval;

  /// Seconds without edits before changes are committed.
  final int commitDelay;

  /// Fingerprint of the vault's git-crypt key (kept after turning encryption off, so old
  /// encrypted versions in history still open).
  final String? encryptionKey;

  GitAuthor get author => GitAuthor(authorName, authorEmail);

  static const _keep = Object();

  /// Nullable fields: pass null to clear them.
  GitVaultSettings copyWith({
    String? remoteUrl,
    String? branch,
    Object? accountId = _keep,
    String? authorName,
    String? authorEmail,
    String? deviceName,
    bool? autoSync,
    bool? syncOnCellular,
    int? checkInterval,
    int? commitDelay,
    Object? encryptionKey = _keep,
  }) =>
      GitVaultSettings(
        remoteUrl: remoteUrl ?? this.remoteUrl,
        branch: branch ?? this.branch,
        accountId: identical(accountId, _keep) ? this.accountId : accountId as String?,
        authorName: authorName ?? this.authorName,
        authorEmail: authorEmail ?? this.authorEmail,
        deviceName: deviceName ?? this.deviceName,
        autoSync: autoSync ?? this.autoSync,
        syncOnCellular: syncOnCellular ?? this.syncOnCellular,
        checkInterval: checkInterval ?? this.checkInterval,
        commitDelay: commitDelay ?? this.commitDelay,
        encryptionKey: identical(encryptionKey, _keep) ? this.encryptionKey : encryptionKey as String?,
      );

  // Persistence. Every key written (an earlier version of Note Duo wants every non-optional
  // one).

  Map<String, Object?> toJson() => {
        if (accountId != null) 'accountID': accountId,
        'authorEmail': authorEmail,
        'authorName': authorName,
        'autoSync': autoSync,
        'branch': branch,
        'checkInterval': checkInterval,
        'commitDelay': commitDelay,
        'deviceName': deviceName,
        if (encryptionKey != null) 'encryptionKey': encryptionKey,
        'remoteURL': remoteUrl,
        'syncOnCellular': syncOnCellular,
      };

  /// Null when [json] lacks a required key or has the wrong types.
  static GitVaultSettings? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final url = json['remoteURL'], branch = json['branch'], name = json['authorName'];
    final email = json['authorEmail'], device = json['deviceName'];
    if (url is! String || branch is! String || name is! String || email is! String || device is! String) {
      return null;
    }
    T? opt<T>(String key) => json[key] is T ? json[key] as T : null;
    return GitVaultSettings(
      remoteUrl: url,
      branch: branch,
      accountId: opt<String>('accountID'),
      authorName: name,
      authorEmail: email,
      deviceName: device,
      autoSync: opt<bool>('autoSync') ?? true,
      syncOnCellular: opt<bool>('syncOnCellular') ?? true,
      checkInterval: opt<int>('checkInterval') ?? 30,
      commitDelay: opt<int>('commitDelay') ?? 10,
      encryptionKey: opt<String>('encryptionKey'),
    );
  }

  static String filePath(String vaultFolder) => p.join(vaultFolder, '.git', 'noteduo', 'settings.json');

  /// Null when the folder has no settings (not a git vault) or they can't be read.
  static Future<GitVaultSettings?> load(String vaultFolder) async {
    try {
      return fromJson(jsonDecode(await File(filePath(vaultFolder)).readAsString()));
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Atomic: a temporary file (its own random name, so two saves at once don't share one)
  /// renamed over the old one.
  Future<void> save(String vaultFolder) async {
    final file = File(filePath(vaultFolder));
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.${Random().nextInt(1 << 32).toRadixString(36)}.tmp');
    try {
      await temp.writeAsString('${const JsonEncoder.withIndent('  ').convert(toJson())}\n', flush: true);
      await temp.rename(file.path);
    } on Object {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
  }

  /// Whether [vaultFolder] is a vault synced with git (a repository and our settings).
  static bool isGitVault(String vaultFolder) =>
      File(p.join(vaultFolder, '.git', 'HEAD')).existsSync() && File(filePath(vaultFolder)).existsSync();

  @override
  bool operator ==(Object other) =>
      other is GitVaultSettings &&
      other.remoteUrl == remoteUrl &&
      other.branch == branch &&
      other.accountId == accountId &&
      other.authorName == authorName &&
      other.authorEmail == authorEmail &&
      other.deviceName == deviceName &&
      other.autoSync == autoSync &&
      other.syncOnCellular == syncOnCellular &&
      other.checkInterval == checkInterval &&
      other.commitDelay == commitDelay &&
      other.encryptionKey == encryptionKey;

  @override
  int get hashCode => Object.hash(remoteUrl, branch, accountId, authorName, authorEmail, deviceName, autoSync,
      syncOnCellular, checkInterval, commitDelay, encryptionKey);
}

/// A repository address as people paste it: `https://github.com/me/notes`,
/// `github.com/me/notes.git`, `git@github.com:me/notes.git`. Always https.
final class GitRemoteAddress {
  GitRemoteAddress._(this.uri);

  /// Null when [text] isn't a repository address (no host with a dot, or fewer than two
  /// path components).
  static GitRemoteAddress? tryParse(String text) {
    var s = text.trim();
    if (s.isEmpty || s.contains(' ')) return null;
    // scp-like SSH form → https
    final at = s.indexOf('@');
    if (!s.contains('://') && at >= 0) {
      final colon = s.indexOf(':', at);
      if (colon >= 0) s = 'https://${s.substring(at + 1, colon)}/${s.substring(colon + 1)}';
    }
    if (s.startsWith('ssh://')) {
      final rest = s.substring(6), user = rest.indexOf('@');
      s = 'https://${user < 0 ? rest : rest.substring(user + 1)}';
    }
    if (s.startsWith('http://')) s = 'https://${s.substring(7)}';
    if (!s.startsWith('https://')) s = 'https://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    final parsed = Uri.tryParse(s);
    if (parsed == null || !parsed.host.contains('.')) return null;
    final segments = parsed.pathSegments.where((part) => part.isNotEmpty).toList();
    if (segments.length < 2) return null;
    return GitRemoteAddress._(Uri(
      scheme: 'https',
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
      pathSegments: segments,
    ));
  }

  final Uri uri;

  String get url => uri.toString();
  String get host => uri.host.toLowerCase();

  /// "me/notes"
  String get repositoryPath {
    final path = uri.pathSegments.join('/');
    return path.endsWith('.git') ? path.substring(0, path.length - 4) : path;
  }

  /// "notes"
  String get repositoryName {
    final name = repositoryPath.split('/').last;
    return name.isEmpty ? 'Vault' : name;
  }

  /// "GitHub › me/notes"
  String get displayName {
    final hostName = switch (host) {
      'github.com' => 'GitHub',
      'gitlab.com' => 'GitLab',
      'bitbucket.org' => 'Bitbucket',
      'codeberg.org' => 'Codeberg',
      _ => host,
    };
    return '$hostName › $repositoryPath';
  }

  @override
  bool operator ==(Object other) => other is GitRemoteAddress && other.uri == uri;
  @override
  int get hashCode => uri.hashCode;
  @override
  String toString() => url;
}
