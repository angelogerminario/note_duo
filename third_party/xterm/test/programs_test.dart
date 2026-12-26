// What programs send that upstream misread or lacked (CHANGES.md), beyond the recorded sessions.
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';
import 'package:xterm/xterm.dart';

void main() {
  late Terminal t;
  late List<String> said;

  setUp(() {
    said = [];
    t = Terminal(onOutput: said.add)..resize(40, 6);
  });

  String row(int i) => t.buffer.lines[i].getText().trimRight();
  int flags(int x) => t.buffer.lines[0].getAttributes(x);

  test('bold ends with 22; keyboard modes are no text styles', () {
    t.write('\x1b[1mA\x1b[22mB\x1b[>4;2mC\x1b[4:3mD\x1b[4:0mE');
    expect([for (var x = 0; x < 5; x++) flags(x)], [CellFlags.bold, 0, 0, CellFlags.underline, 0]);
  });

  test('strings for the terminal itself are not printed, however they are cut up', () {
    for (final s in ['\x1bP+q544e\x1b\\', '\x1b_Gi=31;AAAA\x1b\\', '\x1b^private\x1b\\', '\x1bXtext\x1b\\']) {
      s.split('').forEach(t.write);
    }
    t.write('ok');
    expect(row(0), 'ok');
  });

  test('a synchronized frame: the view hears of it once, at its end, or after a second', () {
    fakeAsync((async) {
      var heard = 0;
      t.addListener(() => heard++);
      t.write('\x1b[?2026h');
      t.write('half a ');
      t.write('frame');
      async.flushMicrotasks();
      expect(heard, 0);
      t.write('\x1b[?2026l');
      async.flushMicrotasks();
      expect(heard, greaterThan(0));

      heard = 0;
      t.write('\x1b[?2026hnever ended');
      async.elapse(const Duration(seconds: 2));
      expect(heard, greaterThan(0));
    });
  });

  test('it answers: the cursor’s place from 1, the modes it knows', () {
    t.write('\x1b[3;5H\x1b[6n\x1b[?2026\$p\x1b[?25\$p\x1b[?9999\$p');
    expect(said, ['\x1b[3;5R', '\x1b[?2026;2\$y', '\x1b[?25;1\$y', '\x1b[?9999;0\$y']);
  });

  test('the cursor’s shape is the program’s until it gives it back', () {
    t.write('\x1b[6 q');
    expect(t.cursorType, TerminalCursorType.verticalBar);
    t.write('\x1b[4 q');
    expect(t.cursorType, TerminalCursorType.underline);
    t.write('\x1b[0 q');
    expect(t.cursorType, isNull);
  });

  test('accents join their letter and are copied with it', () {
    t.write('cafe\u0301 |');
    expect(t.buffer.cursorX, 6);
    expect(row(0), 'cafe\u0301 |');
  });

  test('copied text keeps the gaps a program jumped over', () {
    t.write('a\x1b[10Gb');
    expect(row(0), 'a        b');
  });

  test('a full-screen program leaves the screen as it was', () {
    t.write('one\r\nprompt> \x1b[?1049h\x1b[2J\x1b[Hfull');
    expect(row(0), 'full');
    t.write('\x1b[?1049l');
    expect([row(0), row(1), t.buffer.cursorX], ['one', 'prompt>', 8]);
  });

  test('the full reset leaves nothing', () {
    t.write('\x1b[1;31mred\x1b[?25l\x1b[2;3r\x1bcplain');
    expect(row(0), 'plain');
    expect([flags(0), t.buffer.lines[0].getForeground(0), t.cursorVisibleMode], [0, 0, true]);
  });

  test('pasted lines end as the Return key does', () {
    t.paste('a\r\nb\nc');
    expect(said.join(), 'a\rb\rc');
    said.clear();
    t.write('\x1b[?2004h');
    t.paste('a\r\nb');
    expect(said.join(), '\x1b[200~a\rb\x1b[201~');
  });

  test('Alt and a letter: the letter as typed', () {
    t.keyInput(TerminalKey.keyB, alt: true);
    t.keyInput(TerminalKey.keyB, alt: true, shift: true);
    expect(said, ['\x1bb', '\x1bB']);
  });
}
