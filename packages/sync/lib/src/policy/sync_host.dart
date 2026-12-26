// What the sync policy needs from the app, as interfaces. The defaults do nothing, for tests and
// for a vault with nothing open.
import 'dart:async';

import 'package:obsidian_md/obsidian_md.dart' show SourceRange;
import 'package:vault/vault.dart';

import '../git/git_types.dart';

/// What happened to an open document when another device's version arrived.
enum IncomingResult {
  /// Not open: the file is merged on disk.
  notOpen,
  merged,

  /// Merged, but both changed the same words: ours stayed (a conflict copy is made).
  conflicted,
}

/// A link to fix after another device renamed a note: [replacement] goes at [range] of
/// [path]'s text, if the text there is still [expected] (it may have changed since indexing).
final class LinkFix {
  const LinkFix({required this.path, required this.range, required this.replacement, this.expected});
  final VaultPath path;
  final SourceRange range;
  final String replacement;
  final String? expected;
}

/// The app's open documents and index.
abstract interface class SyncWorkspace {
  /// Saves every open document (before a commit).
  Future<void> saveAll();

  /// Documents open in the app (merged in memory when another device changed them).
  List<VaultPath> openPaths();

  /// Merges another device's version ([incoming]; [base]: the version both started from,
  /// null when both created the file) into the open document at [path], keeping what was
  /// typed since the last save, and **writes the result to the file** before returning:
  /// the checkout skips that file. Text documents merge with
  /// `VaultContentMerger.mergeText`. [device] names the other device for the UI.
  Future<IncomingResult> applyIncoming(VaultPath path,
      {required String? base, required String incoming, required String device});

  /// Another device deleted [path], which is open here.
  void markDeletedRemotely(VaultPath path, String device);

  /// The open document's text; null when [path] isn't open.
  String? openText(VaultPath path);

  /// Replaces an open document's text and saves it. False when [path] isn't open.
  Future<bool> replaceOpenText(VaultPath path, String text);

  /// The link edits renaming [from] to [to] needs, computed now (while the index still knows
  /// the old name) and applied after the checkout.
  Future<List<LinkFix>> planLinkFixes(VaultPath from, VaultPath to);

  /// Encrypted vaults: file protection on the vault folder (iOS Data Protection), or off.
  Future<void> protectFiles(bool on);
}

/// Nothing open, no index.
final class NoWorkspace implements SyncWorkspace {
  const NoWorkspace();
  @override
  Future<void> saveAll() async {}
  @override
  List<VaultPath> openPaths() => const [];
  @override
  Future<IncomingResult> applyIncoming(VaultPath path,
          {required String? base, required String incoming, required String device}) async =>
      IncomingResult.notOpen;
  @override
  void markDeletedRemotely(VaultPath path, String device) {}
  @override
  String? openText(VaultPath path) => null;
  @override
  Future<bool> replaceOpenText(VaultPath path, String text) async => false;
  @override
  Future<List<LinkFix>> planLinkFixes(VaultPath from, VaultPath to) async => const [];
  @override
  Future<void> protectFiles(bool on) async {}
}

/// Hosting accounts: tokens live in the Keychain, never in a vault.
abstract interface class SyncAccounts {
  /// Null when the account is gone or its token isn't on this device.
  Future<GitCredentials?> credentials(String accountId);

  /// The host took the token.
  void markWorking(String accountId);

  /// The host refused the token.
  void markFailed(String accountId);
}

final class NoAccounts implements SyncAccounts {
  const NoAccounts();
  @override
  Future<GitCredentials?> credentials(String accountId) async => null;
  @override
  void markWorking(String accountId) {}
  @override
  void markFailed(String accountId) {}
}

/// The device's network, as the platform's monitor reports it.
final class NetworkPath {
  const NetworkPath({this.available = true, this.expensive = false});
  final bool available;

  /// Cellular or a personal hotspot.
  final bool expensive;

  @override
  bool operator ==(Object other) => other is NetworkPath && other.available == available && other.expensive == expensive;
  @override
  int get hashCode => Object.hash(available, expensive);
}

abstract interface class NetworkMonitor {
  NetworkPath get current;
  Stream<NetworkPath> get changes;
}

/// Always available (tests, the Mac without a monitor).
final class AlwaysOnline implements NetworkMonitor {
  const AlwaysOnline();
  @override
  NetworkPath get current => const NetworkPath();
  @override
  Stream<NetworkPath> get changes => const Stream.empty();
}
