// Where a file dropped at an offset goes in a note's text.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';

void main() {
  /// The text split where a drop on the first [on] lands.
  (String, bool) land(String text, String on, {int into = 1}) {
    final at = fileLanding(EditorDoc(text), text.indexOf(on) + into);
    return ('${text.substring(0, at.offset)}|${text.substring(at.offset)}', at.below);
  }

  test('at the end of its line, or before it on its start', () {
    expect(land('One two\nThree\n', 'two'), ('One two|\nThree\n', true));
    expect(land('One\nTwo\n', 'Two', into: 0), ('One\n|Two\n', false));
    expect(land('- a\n- b\n', 'a', into: 0), ('- a|\n- b\n', true));
  });

  test('after code, a table and the properties, never inside', () {
    expect(land('```\ncode\n```\nEnd', 'code'), ('```\ncode\n```\n|End', true));
    expect(land('| a | b |\n| - | - |\n| c | d |\n\nEnd', 'c').$1, endsWith('| c | d |\n|\nEnd'));
    expect(land('---\nup: x\n---\nEnd', '---', into: 0), ('---\nup: x\n---\n|End', true));
  });

  test('outside the text it goes to an end', () {
    expect(fileLanding(EditorDoc('One'), 99).offset, 3);
    expect(fileLanding(EditorDoc(''), 0).offset, 0);
  });
}
