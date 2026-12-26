import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart' show IncomingResult;
import 'package:vault/vault.dart';

// The open documents as the git sync sees them: found by path, saved together.

final class FakeDocument implements OpenDocument {
  FakeDocument(String path, {this.failSave = false}) : path = VaultPath(path);

  @override
  final VaultPath path;
  final bool failSave;
  int flushes = 0;
  final incoming = <String>[];
  String? deletedBy;

  @override
  Future<void> flush() async {
    flushes++;
    if (failSave) throw StateError('disk full');
  }

  @override
  String? get openText => 'text of $path';
  @override
  Future<bool> replaceText(String text) async => true;
  @override
  Future<IncomingResult> takeIncoming({
    required String? base,
    required String incoming,
    required String device,
  }) async {
    this.incoming.add('$device: $incoming');
    return IncomingResult.merged;
  }

  @override
  void deletedRemotely(String device) => deletedBy = device;
}

void main() {
  test('other saves are tried with the documents, until taken out', () async {
    final documents = OpenDocuments();
    var saves = 0;
    final remove = documents.addSave(() async {
      saves++;
      throw StateError('disk full');
    });
    await documents.saveAll();
    expect(saves, 1);
    remove();
    await documents.saveAll();
    expect(saves, 1);
  });

  test('found by path; one that fails to save doesn’t stop the others; taken out', () async {
    final documents = OpenDocuments();
    final a = FakeDocument('Notes/A.md', failSave: true), b = FakeDocument('Boards/B.canvas');
    final removeA = documents.add(a);
    documents.add(b);
    expect(documents.openPaths(), [a.path, b.path]);

    await documents.saveAll();
    expect((a.flushes, b.flushes), (1, 1));

    final result = await documents.applyIncoming(
      VaultPath('Boards/B.canvas'),
      base: null,
      incoming: 'theirs',
      device: 'Mac',
    );
    expect(result, IncomingResult.merged);
    expect(b.incoming, ['Mac: theirs']);
    expect(
      await documents.applyIncoming(VaultPath('Other.md'), base: null, incoming: '', device: 'Mac'),
      IncomingResult.notOpen,
    );
    documents.markDeletedRemotely(VaultPath('Notes/A.md'), 'iPad');
    expect(a.deletedBy, 'iPad');
    expect(documents.openText(VaultPath('Notes/A.md')), 'text of Notes/A.md');
    expect(await documents.replaceOpenText(VaultPath('Other.md'), 'x'), isFalse);

    removeA();
    expect(documents.openPaths(), [b.path]);
    expect(documents.openText(VaultPath('Notes/A.md')), isNull);
  });
}
