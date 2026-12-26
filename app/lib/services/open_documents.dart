import 'package:sync/sync.dart' show IncomingResult, LinkFix, SyncWorkspace;
import 'package:vault/vault.dart';

/// A note or a canvas open in the app, as its vault sees it: saved before a commit and when
/// the vault closes, and merged in memory when a git sync brings another device's version (a
/// pending save can't write over what arrived). The documents register with the session.
abstract interface class OpenDocument {
  VaultPath get path;

  /// Writes the unsaved changes now.
  Future<void> flush();

  /// The text with its unsaved edits; null when the file is what counts (a canvas).
  String? get openText;

  /// Takes [text] as its own (a restored version, fixed links) and saves it; false when it
  /// can't (the file is written instead and the document follows it).
  Future<bool> replaceText(String text);

  /// Merges another device's version ([incoming]; [base]: the version both started from, null
  /// when both created the file) with the unsaved changes and **writes the result** before
  /// returning (the checkout skips the file). [device] names the other device.
  Future<IncomingResult> takeIncoming({
    required String? base,
    required String incoming,
    required String device,
  });

  /// Another device deleted the file.
  void deletedRemotely(String device);
}

/// The documents open in a vault, and the git sync's view of them.
final class OpenDocuments implements SyncWorkspace {
  final _documents = <OpenDocument>[];
  final _saves = <Future<void> Function()>[];

  List<OpenDocument> get documents => List.unmodifiable(_documents);

  /// Adds [document]; the function returned takes it out.
  void Function() add(OpenDocument document) {
    _documents.add(document);
    return () => _documents.remove(document);
  }

  /// Runs [save] with the documents' own ([saveAll]); the function returned takes it out.
  void Function() addSave(Future<void> Function() save) {
    _saves.add(save);
    return () => _saves.remove(save);
  }

  OpenDocument? _at(VaultPath path) => _documents.where((d) => d.path.key == path.key).firstOrNull;

  @override
  Future<void> saveAll() => Future.wait([
    // Each tells its own failure; one doesn't stop the others.
    for (final save in [for (final d in _documents) d.flush, ..._saves]) save().catchError((Object _) {}),
  ]);

  @override
  List<VaultPath> openPaths() => [for (final document in _documents) document.path];

  @override
  Future<IncomingResult> applyIncoming(
    VaultPath path, {
    required String? base,
    required String incoming,
    required String device,
  }) async =>
      await _at(path)?.takeIncoming(base: base, incoming: incoming, device: device) ?? IncomingResult.notOpen;

  @override
  void markDeletedRemotely(VaultPath path, String device) => _at(path)?.deletedRemotely(device);

  @override
  String? openText(VaultPath path) => _at(path)?.openText;

  @override
  Future<bool> replaceOpenText(VaultPath path, String text) async =>
      await _at(path)?.replaceText(text) ?? false;

  // None yet: link fixes after another device renamed a note need the index.
  @override
  Future<List<LinkFix>> planLinkFixes(VaultPath from, VaultPath to) async => const [];

  // `vault_protection.dart` protects the files.
  @override
  Future<void> protectFiles(bool on) async {}
}
