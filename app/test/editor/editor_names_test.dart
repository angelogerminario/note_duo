import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/editor_names.dart';
import 'package:obsidian_md/obsidian_md.dart';

void main() {
  test('every thing has a name and an icon of its own', () {
    const all = EditorName.values;
    expect({for (final n in all) n.label}, hasLength(all.length));
    expect({for (final n in all) n.icon}, hasLength(all.length));
  });

  test('the / menu calls each thing by its name', () {
    for (final item in slashItems(const LocalDate(2026, 1, 1))) {
      final name = EditorName.of(item.template);
      switch (name) {
        case EditorName.callout:
          expect(item.title, startsWith('Callout: '));
        case EditorName.date:
          expect(const ['Today', 'Yesterday', 'Tomorrow'], contains(item.title));
        case _:
          expect(item.title, name.label);
      }
    }
  });

  test('styles, headings and lists each run a command', () {
    for (final name in [...EditorName.styles, ...EditorName.headings, ...EditorName.lists]) {
      expect(name.command, isNotNull, reason: name.label);
    }
    expect([
      for (final n in EditorName.values)
        if (n.keys != null) n,
    ], containsAll([EditorName.bold, EditorName.link]));
  });
}
