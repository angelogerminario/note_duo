// The choices of Settings › Appearance: a theme's own value among the steps offered, and the order
// of the themes.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/theme_values.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  test('a theme’s own number is offered in its place among the steps, one of theirs only once', () {
    const steps = <Step<double>>[(0, 'None'), (0.5, 'Small'), (1, 'Default'), (2, 'Large')];
    expect(stepValues(steps, 1.0), [0, 0.5, 1, 2]);
    expect(stepValues(steps, 0.8), [0, 0.5, 0.8, 1, 2]);
    expect(stepValues(steps, 3.0), [0, 0.5, 1, 2, 3]);
    expect(stepValues(const <Step<String>>[('b', 'B'), ('c', 'C')], 'a'), ['b', 'c', 'a']);
  });

  test('the themes: the app’s own, then the vault’s by name whatever their case', () {
    const vault = VaultThemes({
      'one': ThemeDoc(name: 'zebra'),
      'two': ThemeDoc(name: 'Apple'),
      'three': ThemeDoc(name: 'mango'),
    });
    expect(
      [for (final t in themeEntries(vault)) t.id],
      [
        defaultThemeId,
        for (final b in builtinThemes.skip(1)) 'builtin:${b.id}',
        'vault:two',
        'vault:three',
        'vault:one',
      ],
    );
  });
}
