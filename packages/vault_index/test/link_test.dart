import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// Backlinks, outgoing links and unlinked mentions.

void main() {
  test('backlinks tell apart notes sharing a stem', () {
    final index = makeIndex([
      Note('A/Plan.md'),
      Note('B/Plan.md'),
      Note('B/Linker.md', body: 'See [[Plan]] and [[A/Plan|the A plan]].'),
      Note('Root.md', body: 'Root links [[B/Plan#Goals]].'),
    ]);
    final toA = index.backlinks(p('A/Plan.md'));
    expect(paths(toA.map((b) => b.source)), ['B/Linker.md']);
    expect(toA.first.link.target.alias, 'the A plan');
    expect(toA.first.context, 'See [[Plan]] and [[A/Plan|the A plan]].');

    final toB = index.backlinks(p('B/Plan.md'));
    expect(paths(toB.map((b) => b.source)).toSet(), {'B/Linker.md', 'Root.md'});
    expect(toB.firstWhere((b) => b.source == p('Root.md')).link.target.heading, 'Goals');
  });

  test('backlinks through aliases and embeds', () {
    final index = makeIndex([
      Note('Welcome.md', aliases: ['Start here']),
      Note('Other.md', body: 'Go to [[Start here]] or embed ![[Welcome]].'),
    ], files: ['img/pic.png']);
    final links = index.backlinks(p('Welcome.md'));
    expect([for (final b in links) b.link.kind], [LinkKind.wikiLink, LinkKind.embed]);
  });

  test('backlinks to attachments', () {
    final index = makeIndex([Note('N.md', body: '![[pic.png|300]] and [file](img/pic.png)')],
        files: ['img/pic.png']);
    expect(index.backlinks(p('img/pic.png')), hasLength(2));
  });

  test('links within a note are not backlinks', () {
    final index = makeIndex([Note('N.md', body: 'Jump to [[#Heading]].')]);
    expect(index.backlinks(p('N.md')), isEmpty);
    expect(index.outgoingLinks(p('N.md')), hasLength(1));
  });

  test('outgoing links keep their order and ranges', () {
    const body = '[[One]] then [[Two#^blk]] then [md](Three.md)';
    final index = makeIndex([Note('N.md', body: body)]);
    final links = index.outgoingLinks(p('N.md'));
    // Markdown link targets come from obsidian_md decoded, without `.md`.
    expect([for (final l in links) l.target.target], ['One', 'Two', 'Three']);
    expect(links[1].target.blockId, 'blk');
    expect([for (final l in links) l.kind], [LinkKind.wikiLink, LinkKind.wikiLink, LinkKind.markdown]);
    expect(links[1].targetRange.of(body), 'Two');
    expect(links[2].targetRange.of(body), 'Three.md');
  });

  test('unlinked mentions skip linking notes and partial words', () {
    final index = makeIndex([
      Note('Duo App.md', title: 'Duo App', aliases: ['The Phone']),
      Note('A.md', body: 'I love the duo app.\nAlso the phone is great.'),
      Note('B.md', body: 'Already linked: [[Duo App]]. The duo app rocks.'),
      Note('C.md', body: 'Duo Apps are plural; duo application too.'),
      Note('D.md', body: 'Ça marche: thé phone.'),
    ]);
    final mentions = index.unlinkedMentions(p('Duo App.md'));
    expect(paths(mentions.map((m) => m.source)).toSet(), {'A.md', 'D.md'});
    final a = mentions.where((m) => m.source == p('A.md')).toList();
    expect(a, hasLength(2));
    expect(a[0].range.of('I love the duo app.\nAlso the phone is great.'), 'duo app');
    expect(a[1].context, contains('the phone'));
    final d = mentions.singleWhere((m) => m.source == p('D.md'));
    expect(d.range.of('Ça marche: thé phone.'), 'thé phone');
  });

  test('unlinked mentions match decomposed accents and stay on word boundaries', () {
    final index = makeIndex([
      Note('Café.md'),
      Note('A.md', body: 'Le café est bon. Cafés non. Mon café!'),
    ]);
    final mentions = index.unlinkedMentions(p('Café.md'));
    const body = 'Le café est bon. Cafés non. Mon café!';
    expect([for (final m in mentions) m.range.of(body)], ['café', 'café']);
  });
}
