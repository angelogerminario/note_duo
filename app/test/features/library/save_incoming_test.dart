// A file another app gave (its share sheet): the sheet that asks where it goes, on a fake vault and
// a fake port: saved in a folder and linked in today's note, cancelled, another vault picked, a
// file of the vault's own.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/pdf/pdf_preview.dart';
import 'package:note_duo/platform/incoming_files.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/incoming_screens.dart';
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';

final class _Port implements IncomingFiles {
  _Port(this.waiting);

  List<IncomingFile> waiting;
  final discarded = <String>[];
  bool unreadable = false;
  void Function()? _arrived;

  void give(List<IncomingFile> files) {
    waiting = files;
    _arrived!();
  }

  @override
  void listen(void Function()? arrived) => _arrived = arrived;

  @override
  Future<List<IncomingFile>> take() async {
    final files = waiting;
    waiting = const [];
    return files;
  }

  @override
  Future<Uint8List> read(IncomingFile file) async =>
      unreadable ? throw VaultNotFound(VaultPath('x')) : utf8.encode('from ${file.name}');

  @override
  Future<void> discard(IncomingFile file) async => discarded.add(file.name);
}

IncomingFile _file(String name, {String? original}) =>
    (name: name, path: '/tmp/incoming/1/$name', size: 5100000, original: original);

void main() {
  late _Port port;

  Future<FakeVaultHost> open(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    List<IncomingFile> waiting = const [],
    MemoryVaultRegistryStore? store,
  }) async {
    port = _Port(waiting);
    final host = await hostWith({'Ideas.md': '# Ideas', 'Reading/List.md': 'Books'});
    host.files['b'] = MemoryFileSystem();
    await pumpNoteDuo(
      tester,
      host,
      store ?? alphaOpen(),
      size: size,
      overrides: [
        incomingFilesPortProvider.overrideWithValue(port),
        pdfPreviewProvider.overrideWith((ref, path) async => (pages: 64, first: null)),
      ],
    );
    return host;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1)); // the vault is listed again
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

  Future<String> read(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));

  Future<bool> exists(WidgetTester tester, String path) => sessionOf(tester).vault.exists(VaultPath(path));

  String today(WidgetTester tester) => sessionOf(tester).config.dailyNoteOf(DateTime.now()).value;

  for (final size in [const Size(402, 874), const Size(1100, 900)]) {
    testWidgets('it opened the app: a folder picked, saved, linked in today’s note (${size.width})', (
      tester,
    ) async {
      await open(tester, size: size, waiting: [_file('City trees.pdf')]);
      expect(text(tester, 'incoming-name'), 'City trees.pdf');
      expect(text(tester, 'incoming-facts'), 'PDF · 64 pages · 5.1 MB');
      for (final key in ['incoming-cancel', 'incoming-save', 'incoming-folder', 'incoming-link']) {
        expectOnScreen(tester, find.byKey(Key(key)));
      }
      await tap(tester, 'incoming-folder');
      await tap(tester, 'move-to-Reading');
      await tap(tester, 'incoming-save');
      expect(await read(tester, 'Reading/City trees.pdf'), 'from City trees.pdf');
      expect(await read(tester, today(tester)), '[[City trees.pdf]]\n');
      expect(find.byKey(const Key('save-incoming')), findsNothing);
      expect(port.discarded, ['City trees.pdf']);

      // Another one: the folder is the last one's, the link goes under the first.
      port.give([_file('Birds.pdf')]);
      await tester.pumpAndSettle();
      await tap(tester, 'incoming-save');
      expect(await exists(tester, 'Reading/Birds.pdf'), isTrue);
      expect(await read(tester, today(tester)), '[[City trees.pdf]]\n[[Birds.pdf]]\n');
      await closeApp(tester);
    });
  }

  testWidgets('cancelled: nothing saved, the copy let go; no link when none is wanted', (tester) async {
    await open(tester);
    port.give([_file('A.zip'), _file('B.zip')]);
    await tester.pumpAndSettle();
    expect(text(tester, 'incoming-name'), 'A.zip and 1 more');
    await tap(tester, 'incoming-cancel');
    expect(await exists(tester, 'A.zip'), isFalse);
    expect(port.discarded, ['A.zip', 'B.zip']);

    port.give([_file('A.zip'), _file('B.zip')]);
    await tester.pumpAndSettle();
    await tap(tester, 'incoming-link');
    await tap(tester, 'incoming-link-none');
    await tap(tester, 'incoming-save');
    expect(await exists(tester, 'A.zip'), isTrue);
    expect(await exists(tester, 'B.zip'), isTrue);
    expect(await exists(tester, today(tester)), isFalse);
    await closeApp(tester);
  });

  testWidgets('a file that can’t be read says so and the sheet stays', (tester) async {
    await open(tester);
    port.unreadable = true;
    port.give([_file('A.zip')]);
    await tester.pumpAndSettle();
    await tap(tester, 'incoming-save');
    expect(find.byKey(const Key('incoming-error')), findsOneWidget);
    expect(find.byKey(const Key('save-incoming')), findsOneWidget);
    expect(port.discarded, isEmpty);
    await tap(tester, 'incoming-cancel');
    await closeApp(tester);
  });

  testWidgets('another vault picked: it opens, and the sheet with it', (tester) async {
    await open(tester, store: MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a')));
    port.give([_file('A.zip')]);
    await tester.pumpAndSettle();
    await tap(tester, 'incoming-vault');
    await tap(tester, 'incoming-vault-b');
    expect(sessionOf(tester).record.id, 'b');
    expect(find.byKey(const Key('save-incoming')), findsOneWidget);
    expect(port.discarded, isEmpty);
    await tap(tester, 'incoming-save');
    expect(await exists(tester, 'A.zip'), isTrue);
    await closeApp(tester);
  });

  testWidgets('a vault that can’t be opened says so; the sheet comes back here', (tester) async {
    final host = await open(tester, store: MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a')));
    host.failing.add('b');
    port.give([_file('A.zip')]);
    await tester.pumpAndSettle();
    await tap(tester, 'incoming-vault');
    await tap(tester, 'incoming-vault-b');
    expect(find.byKey(const Key('file-error')), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(sessionOf(tester).record.id, 'a');
    await tap(tester, 'incoming-save');
    expect(await exists(tester, 'A.zip'), isTrue);
    await closeApp(tester);
  });

  testWidgets('a file of this vault opened from the Files app opens here, not copied', (tester) async {
    await open(tester);
    final root = sessionOf(tester).root;
    port.give([_file('Ideas.md', original: '/private$root/Ideas.md')]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-incoming')), findsNothing);
    expect(pageTitle(tester), 'Ideas');
    expect(await exists(tester, 'Ideas 1.md'), isFalse);
    expect(port.discarded, ['Ideas.md']);
    await closeApp(tester);
  });

  test('a path in the vault, with /private or without; one beside it isn’t', () {
    expect(pathWithin('/var/v', '/private/var/v/a/b.md')?.value, 'a/b.md');
    expect(pathWithin('/private/var/v/', '/var/v/b.md')?.value, 'b.md');
    expect(pathWithin('/var/v', '/var/vault/b.md'), isNull);
    expect(pathWithin('/var/v', null), isNull);
  });
}
