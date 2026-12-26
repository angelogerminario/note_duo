// Folders' looks (FILE_FORMATS.md, "Folder looks"): a hidden `.noteduo-folder.json` in the
// folder, never listed, moving with it, watched like a file.
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

void main() {
  group('FolderLook', () {
    test('reads, keeps unknown keys, writes them back', () {
      final look = FolderLook.decode('{"version": 2, "icon": "book-open", "color": "#3366FF", "badge": 3}');
      expect((look.icon, look.color), ('book-open', '#3366FF'));
      expect(look.extra, {'badge': 3});
      expect(look.toJson(), {'version': 1, 'icon': 'book-open', 'color': '#3366FF', 'badge': 3});
      expect(look.withIcon(null).withColor(null).isEmpty, isFalse, reason: 'the unknown key stays');
      expect(const FolderLook(icon: 'x').withIcon(null).isEmpty, isTrue);
    });

    test('anything else is the plain folder', () {
      for (final text in ['', 'nope', '[1]', '{"icon": 4, "color": "  "}']) {
        expect(FolderLook.decode(text), FolderLook.none, reason: text);
      }
    });

    test('the look file of a folder', () {
      expect(FolderLook.fileOf(VaultPath('A/B')).value, 'A/B/.noteduo-folder.json');
      expect(FolderLook.isFile(VaultPath('A/.noteduo-folder.json')), isTrue);
      expect(FolderLook.isFile(VaultPath('.noteduo-folder.json')), isFalse, reason: 'the root has none');
      expect(FolderLook.isFile(VaultPath('.trash/A/.noteduo-folder.json')), isFalse);
      expect(FolderLook.isFile(VaultPath('A/look.json')), isFalse);
    });
  });

  onEachFileSystem((make) {
    test('set, read back, never listed; an empty look deletes the file', () async {
      final t = make();
      await t.vault.createFolder(t.p('Projects/Garden'));
      await t.vault.writeText(t.p('Projects/Garden/Plan.md'), 'x');
      await t.vault.setFolderLook(t.p('Projects'), const FolderLook(icon: 'briefcase', color: 'blue'));
      await t.vault.setFolderLook(t.p('Projects/Garden'), const FolderLook(icon: 'sprout'));
      expect(await t.vault.folderLooks(), {
        t.p('Projects'): const FolderLook(icon: 'briefcase', color: 'blue'),
        t.p('Projects/Garden'): const FolderLook(icon: 'sprout'),
      });
      expect(await t.rawRead('Projects/.noteduo-folder.json'), contains('"icon" : "briefcase"'));
      final listed = [for (final i in await t.vault.allItems()) i.path.value];
      expect(listed, ['Projects', 'Projects/Garden', 'Projects/Garden/Plan.md']);
      expect([for (final i in await t.vault.items(t.p('Projects'))) i.path.value], ['Projects/Garden']);

      await t.vault.setFolderLook(t.p('Projects/Garden'), FolderLook.none);
      expect(await t.fileExists('Projects/Garden/.noteduo-folder.json'), isFalse);
      expect((await t.vault.folderLooks()).keys, [t.p('Projects')]);
      await t.vault.setFolderLook(t.p('Projects/Garden'), FolderLook.none); // nothing to delete
      await expectLater(
        t.vault.setFolderLook(VaultPath.root, const FolderLook(icon: 'x')),
        throwsA(isA<VaultInvalidName>()),
      );
      await expectLater(
        t.vault.setFolderLook(t.p('Nope'), const FolderLook(icon: 'x')),
        throwsA(isA<VaultNotFound>()),
      );
    });

    test('the look moves with its folder and goes to the trash with it', () async {
      final t = make();
      await t.vault.createFolder(t.p('Trip'));
      await t.vault.setFolderLook(t.p('Trip'), const FolderLook(color: 'green'));
      await t.vault.move(t.p('Trip'), t.p('Archive/Trip 2025'));
      expect(await t.vault.folderLooks(), {t.p('Archive/Trip 2025'): const FolderLook(color: 'green')});
      await t.vault.trash(t.p('Archive'));
      expect(await t.vault.folderLooks(), isEmpty, reason: 'looks in the trash are not shown');
    });

    test('the watcher reports a look changed by another app, and not our own again', () async {
      final t = make();
      await t.vault.createFolder(t.p('Inbox'));
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow();
      await t.vault.setFolderLook(t.p('Inbox'), const FolderLook(icon: 'inbox'));
      await t.vault.pollNow();
      expect(log.events, [VaultCreated(t.p('Inbox/.noteduo-folder.json'))]);
      expect(await t.vault.folderLooks(), {t.p('Inbox'): const FolderLook(icon: 'inbox')});

      await t.externalWrite('Inbox/.noteduo-folder.json', '{"version": 1, "icon": "mail", "color": "red"}');
      await t.vault.pollNow();
      expect(log.events.last, VaultModified(t.p('Inbox/.noteduo-folder.json')));
      expect(await t.vault.folderLooks(), {t.p('Inbox'): const FolderLook(icon: 'mail', color: 'red')});

      await t.externalWrite('Notes/.noteduo-folder.json', '{"icon": "notebook"}');
      await t.vault.pollNow();
      expect(log.events, contains(VaultCreated(t.p('Notes/.noteduo-folder.json'))));
      expect((await t.vault.folderLooks()).keys, unorderedEquals([t.p('Inbox'), t.p('Notes')]));
      await log.stop();
    });
  });
}
