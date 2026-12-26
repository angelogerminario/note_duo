// A Markdown link without a scheme: the vault's note when there is one, else a web address.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/note_links.dart';
import 'package:note_duo/platform/link_opener.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

void main() {
  testWidgets('a note’s name opens the note, an address the web', (tester) async {
    final opened = <Uri>[];
    await pumpNoteDuo(
      tester,
      await hostWith({'Plan.md': '# Plan\n', 'Sub/My notes.md': 'x\n'}),
      alphaOpen(),
      overrides: [
        linkOpenerProvider.overrideWithValue((link) async {
          opened.add(link);
          return true;
        }),
      ],
    );
    final container = containerOf(tester);
    final links = WorkspaceLinks(container, VaultPath('Plan.md'));
    Future<Destination?> follow(String url) async {
      await links.open(UrlLinkTarget(url));
      await tester.pumpAndSettle();
      return container.read(workspaceProvider).requireValue.activeTab.destination;
    }

    expect(
      await follow('Sub/My%20notes.md#Top'),
      NoteDestination(VaultPath('Sub/My notes.md'), anchor: 'Top'),
    );
    await follow('missing.md');
    expect(opened, isEmpty);
    await follow('example.com/a');
    await follow('www.example.com');
    expect(opened.map((u) => '$u'), ['https://example.com/a', 'https://www.example.com']);
  });
}
