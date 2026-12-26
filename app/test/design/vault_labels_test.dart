// Where a vault is, in the few words of its row in the vault list.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/vault_labels.dart';
import 'package:note_duo/services/services.dart';

VaultRecord _folder(String path) =>
    VaultRecord(id: 'f', kind: VaultKind.folder, name: path.split('/').last, path: path, editable: true);

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('this device by its name, a git vault by its repository', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    const own = VaultRecord(id: 'a', kind: VaultKind.builtIn, name: 'Vault', folderName: 'Vault');
    const git = VaultRecord(id: 'g', kind: VaultKind.git, name: 'Work', folderName: 'Work');
    expect(vaultPlaceShort(own), 'On this Mac');
    expect(vaultPlaceShort(git, repository: 'octo/work'), 'Git · octo/work');
    expect(vaultPlaceShort(git), 'Git', reason: 'its repository not read (yet)');
  });

  test('a folder in iCloud Drive says so, another one its last two parts', () {
    const cloud = '/Users/me/Library/Mobile Documents';
    expect(vaultPlaceShort(_folder('$cloud/com~apple~CloudDocs/Recipes')), 'iCloud Drive › Recipes');
    expect(vaultPlaceShort(_folder('$cloud/com~apple~CloudDocs/a/b/c')), 'iCloud Drive › … › b › c');
    expect(
      vaultPlaceShort(_folder('$cloud/iCloud~md~obsidian/Documents/Notes')),
      'iCloud Drive › Obsidian › Notes',
    );
    expect(vaultPlaceShort(_folder('/Volumes/Work/Notes')), '… › Work › Notes');
  });
}
