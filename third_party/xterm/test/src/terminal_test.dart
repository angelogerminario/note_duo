import 'package:test/test.dart';
import 'package:xterm/core.dart';

void main() {
  group('Hostile output and pastes', () {
    test('a paste can not end itself, press a key or run by itself', () {
      final typed = <String>[];
      final terminal = Terminal(onOutput: typed.add);
      terminal.write('\x1b[?2004h');
      terminal.paste('a\x1b[201~\nb\x03\tc\u009b');
      expect(typed, ['\x1b[200~a[201~\rb\tc\x1b[201~']);

      typed.clear();
      terminal.write('\x1b[?2004l');
      terminal.paste('one\ntwo');
      expect(typed, ['one\rtwo'], reason: 'nobody to ask');
      typed.clear();
      void Function()? yes;
      terminal.onLinesPasted = (text, paste) => yes = paste;
      terminal.paste('one\ntwo');
      expect(typed, isEmpty);
      yes!();
      expect(typed, ['one\rtwo']);
      terminal.paste('three');
      expect(typed.last, 'three');
    });

    test('a huge repeat, size, tab stop or string is harmless', () {
      final terminal = Terminal(maxLines: 1000)..resize(2000, 10);
      final watch = Stopwatch()..start();
      terminal.write('a\x1b[2147483647b');
      terminal.write('\x1b[8;20000;2147483647t');
      expect((terminal.viewWidth, terminal.viewHeight), (2000, 10));
      terminal.write('\x1b[1;1500H\x1bH\x1b[g\tx');
      for (final start in ['\x1b]0;', '\x1bPq', '\x1b[']) {
        terminal.write(start);
        for (var i = 0; i < 2000; i++) {
          terminal.write('1' * 1000);
        }
        terminal.write('\x1bc');
      }
      terminal.write('fine');
      expect(terminal.buffer.lines[0].toString(), startsWith('fine'));
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('a title in pieces, ended by ST, BEL or another escape', () {
      final titles = <String>[];
      final terminal = Terminal(onTitleChange: titles.add);
      for (final piece in ['\x1b', ']0;o', 'ne\x1b', '\\', '\x1b]2;two\x07', '\x1b]2;three\x1b[31mred']) {
        terminal.write(piece);
      }
      expect(titles, ['one', 'two', 'three']);
      expect(terminal.buffer.lines[0].toString().trim(), 'red');
    });
  });

  group('Terminal.inputHandler', () {
    test('can be set to null', () {
      final terminal = Terminal(inputHandler: null);
      expect(() => terminal.keyInput(TerminalKey.keyA), returnsNormally);
    });

    test('can be changed', () {
      final handler1 = _TestInputHandler();
      final handler2 = _TestInputHandler();
      final terminal = Terminal(inputHandler: handler1);

      terminal.keyInput(TerminalKey.keyA);
      expect(handler1.events, isNotEmpty);

      terminal.inputHandler = handler2;

      terminal.keyInput(TerminalKey.keyA);
      expect(handler2.events, isNotEmpty);
    });
  });

  group('Terminal.mouseInput', () {
    test('can handle mouse events', () {
      final output = <String>[];

      final terminal = Terminal(onOutput: output.add);

      terminal.mouseInput(
        TerminalMouseButton.left,
        TerminalMouseButtonState.down,
        CellOffset(10, 10),
      );

      expect(output, isEmpty);

      // enable mouse reporting
      terminal.write('\x1b[?1000h');

      terminal.mouseInput(
        TerminalMouseButton.left,
        TerminalMouseButtonState.down,
        CellOffset(10, 10),
      );

      expect(output, ['\x1B[M +,']);
    });
  });

  group('Terminal.reflowEnabled', () {
    test('prevents reflow when set to false', () {
      final terminal = Terminal(reflowEnabled: false);

      terminal.write('Hello World');
      terminal.resize(5, 5);

      expect(terminal.buffer.lines[0].toString(), 'Hello');
      expect(terminal.buffer.lines[1].toString(), isEmpty);
    });

    test('cut off cells are gone when reflow is disabled', () {
      final terminal = Terminal(reflowEnabled: false);

      terminal.write('Hello World');
      terminal.resize(5, 5);
      terminal.resize(20, 5);

      expect(terminal.buffer.lines[0].toString(), 'Hello');
      expect(terminal.buffer.lines[1].toString(), isEmpty);
    });

    test('can be set at runtime', () {
      final terminal = Terminal(reflowEnabled: true);

      terminal.resize(5, 5);
      terminal.write('Hello World');
      terminal.reflowEnabled = false;
      terminal.resize(20, 5);

      expect(terminal.buffer.lines[0].toString(), 'Hello');
      expect(terminal.buffer.lines[1].toString(), ' Worl');
      expect(terminal.buffer.lines[2].toString(), 'd');
    });
  });

  group('Terminal.mouseInput', () {
    test('applys to the main buffer', () {
      final terminal = Terminal(
        wordSeparators: {
          'z'.codeUnitAt(0),
        },
      );

      expect(
        terminal.mainBuffer.wordSeparators,
        contains('z'.codeUnitAt(0)),
      );
    });

    test('applys to the alternate buffer', () {
      final terminal = Terminal(
        wordSeparators: {
          'z'.codeUnitAt(0),
        },
      );

      expect(
        terminal.altBuffer.wordSeparators,
        contains('z'.codeUnitAt(0)),
      );
    });
  });

  group('Terminal.onPrivateOSC', () {
    test(r'works with \a end', () {
      String? lastCode;
      List<String>? lastData;

      final terminal = Terminal(
        onPrivateOSC: (String code, List<String> data) {
          lastCode = code;
          lastData = data;
        },
      );

      terminal.write('\x1b]6\x07');

      expect(lastCode, '6');
      expect(lastData, []);

      terminal.write('\x1b]66;hello world\x07');

      expect(lastCode, '66');
      expect(lastData, ['hello world']);

      terminal.write('\x1b]666;hello;world\x07');

      expect(lastCode, '666');
      expect(lastData, ['hello', 'world']);

      terminal.write('\x1b]hello;world\x07');

      expect(lastCode, 'hello');
      expect(lastData, ['world']);
    });

    test(r'works with \x1b\ end', () {
      String? lastCode;
      List<String>? lastData;

      final terminal = Terminal(
        onPrivateOSC: (String code, List<String> data) {
          lastCode = code;
          lastData = data;
        },
      );

      terminal.write('\x1b]6\x1b\\');

      expect(lastCode, '6');
      expect(lastData, []);

      terminal.write('\x1b]66;hello world\x1b\\');

      expect(lastCode, '66');
      expect(lastData, ['hello world']);

      terminal.write('\x1b]666;hello;world\x1b\\');

      expect(lastCode, '666');
      expect(lastData, ['hello', 'world']);

      terminal.write('\x1b]hello;world\x1b\\');

      expect(lastCode, 'hello');
      expect(lastData, ['world']);
    });

    test('do not receive common osc', () {
      String? lastCode;
      List<String>? lastData;

      final terminal = Terminal(
        onPrivateOSC: (String code, List<String> data) {
          lastCode = code;
          lastData = data;
        },
      );

      terminal.write('\x1b]0;hello world\x07');

      expect(lastCode, isNull);
      expect(lastData, isNull);
    });
  });
}

class _TestInputHandler implements TerminalInputHandler {
  final events = <TerminalKeyboardEvent>[];

  @override
  String? call(TerminalKeyboardEvent event) {
    events.add(event);
    return null;
  }
}
