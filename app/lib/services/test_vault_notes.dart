/// The test vault's notes that aren't bundled files: names a bundle can't hold, a note a day.
library;

import 'dart:math';

import 'package:planner/planner.dart' show addDays, isoDay;

const _odd = 'Odd names';
const _long =
    'A name so long that it never fits in the sidebar, in a tab, in a card on Home '
    'or at the top of a page on any phone';

/// Notes whose names can cause trouble (all allowed on Windows and Android too).
const oddNotes = {
  '$_odd/Odd names.md':
      'Files with names that can cause trouble. Open each, rename it, move it.\n\n'
      '- [[Café ☕]]\n'
      '- [[東京の旅]]\n'
      '- [[🚀]]\n'
      '- [[100% (done) & more, really!]]\n'
      '- [[$_odd/Two notes with one name/Same name|Same name]] and '
      '[[$_odd/Two notes with one name/Inside/Same name|the other one]]\n'
      '- [[$_long]]\n'
      '- [[Empty note]]\n'
      '- [[Very deep]]\n',
  '$_odd/Café ☕.md': 'An accent and an emoji in the name.\n',
  '$_odd/東京の旅.md': 'A Japanese name.\n',
  '$_odd/🚀.md': 'Only an emoji.\n',
  '$_odd/100% (done) & more, really!.md': 'Signs in the name.\n',
  '$_odd/$_long.md': 'A long name.\n',
  '$_odd/Two notes with one name/Same name.md': 'The first one.\n',
  '$_odd/Two notes with one name/Inside/Same name.md': 'The second one.\n',
  '$_odd/One/Two/Three/Four/Five/Six/Very deep.md': 'Seven folders down. Back to [[Start here]].\n',
  '$_odd/Empty note.md': '',
};

/// In the trash: how many days ago, where from, the text.
const trashedNotes = [
  (2, 'Projects/Old plan.md', 'The plan before this one.\n\n- [ ] Ask Sam\n'),
  (9, 'Recipes/Burnt toast.md', 'Never again.\n'),
];

const _morning = [
  'Slept badly, two coffees.',
  'Up early and walked to work.',
  'Rain all morning, stayed in.',
  'Breakfast with [[Giulia Conti]] at the corner bar.',
  'Missed the bus and read [[The Lighthouse Keeper]] at the stop.',
  'Swam before work. Cold.',
  'Worked from home today.',
];
const _work = [
  'Went over [[Duo launch]] with [[Sam Rivera]]. The date holds.',
  '[[Mia Chen]] sent new icons. The blue one is better.',
  '[[Leo Novak]] fixed the crash. We ate cake.',
  'Long meeting, nothing decided.',
  'Wrote half of the store text.',
  'Answered mail until lunch, then finally got some work done.',
  'Went through the [[Duo budget]]. The video cost less than planned.',
];
const _evening = [
  'Made [[Tomato pasta]], too much garlic.',
  'Baked the [[Lemon cake]] for tomorrow.',
  'Watched a film and fell asleep in the middle.',
  'Called home.',
  'Learned ten words of [[Spanish]].',
  'Read forty pages of [[Slow Rivers]].',
  'Looked at hotels for [[Lisbon]].',
];
const _tasks = ['Pay the phone bill', 'Water the plants', 'Call the dentist', 'Buy stamps', 'Fix the bike'];

/// A short note for each of the last [count] days up to [today], the same on every run.
Map<String, String> dailyNotes(DateTime today, {int count = 200}) {
  final r = Random(2026);
  String one(List<String> from) => from[r.nextInt(from.length)];
  final notes = <String, String>{};
  for (var i = 0; i < count; i++) {
    final day = addDays(today, -i);
    final done = i > 0 && r.nextInt(4) > 0;
    notes['Daily/${isoDay(day)}.md'] = [
      '---\nmood: ${1 + r.nextInt(5)}\nsleep: ${5 + r.nextInt(8) / 2}\ntags: [daily]\n---',
      one(_morning),
      one(_work),
      '- [${done ? 'x' : ' '}] ${one(_tasks)}${done ? ' ✅ ${isoDay(day)}' : ''}',
      one(_evening),
      if (i + 1 < count) 'Yesterday: [[${isoDay(addDays(day, -1))}]]',
    ].join('\n\n');
    notes.update('Daily/${isoDay(day)}.md', (text) => '$text\n');
  }
  return notes;
}
