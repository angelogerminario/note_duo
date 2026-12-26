import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/open_documents.dart';
import 'package:note_duo/services/save_failures.dart';
import 'package:vault/vault.dart';

/// A document that tells its listeners of an edit, not of a save that worked.
class _Quiet extends ChangeNotifier with SaveFailures implements OpenDocument {
  var _dirty = false;

  @override
  bool get unsaved => _dirty;

  @override
  VaultPath get path => VaultPath('Plans.md');

  void edit() {
    _dirty = true;
    notifyListeners();
  }

  @override
  Future<void> flush() async {
    _dirty = false;
    saveWorked();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a document closed with unsaved edits is kept until it is saved, then let go', () async {
    final document = _Quiet();
    var gone = false;
    final provider = Provider.autoDispose((ref) {
      keepUntilSaved(ref, document, (path) => path.stem);
      ref.onDispose(() => gone = true);
      return document;
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final tab = container.listen(provider, (_, _) {});
    document.edit();
    tab.close();
    await container.pump();
    expect(gone, isFalse);

    await document.flush();
    await container.pump();
    expect(gone, isTrue);
  });
}
