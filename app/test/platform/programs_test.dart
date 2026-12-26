// What a vault's file or a note's link may never start on Windows and Linux (internal 1334, 1347).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/file_views.dart';

void main() {
  test('scripts, installers and disk images are programs too; a stream is its file', () {
    for (final name in [
      'deploy.sh',
      'tool.py',
      r'C:\Users\Ada\Downloads\x.pyw',
      'App.msix',
      'image.iso',
      'evil.exe::\$DATA',
      'evil.exe:hidden.txt',
      'a/b.c/run.PL',
    ]) {
      expect(startsAProgram(name), isTrue, reason: name);
    }
    for (final name in ['notes:v2.md', 'a.b/readme', 'py', 'shell.md', 'C:/x.y/Photo.HEIC']) {
      expect(startsAProgram(name), isFalse, reason: name);
    }
  });

  test('a link to a handler known to run code goes nowhere on Windows and Linux', () {
    bool may(String link, {bool desktop = true}) => mayOpenLink(Uri.parse(link), desktop: desktop);
    expect(may('ms-msdt:/id PCWDiagnostic'), isFalse);
    expect(may('SEARCH-MS:query=x&crumb=location:\\\\server\\share'), isFalse);
    expect(may('ms-officecmd:{}'), isFalse);
    expect(may('obsidian://open?vault=Notes'), isTrue);
    expect(may('mailto:ada@example.com'), isTrue);
    expect(may('file:///home/ada/run.sh'), isFalse);
    expect(may('ms-msdt:/id PCWDiagnostic', desktop: false), isTrue);
  });

  test('a path typed as a link is a file on Windows; its own folders by name, scripts: nowhere', () {
    bool may(String link) => mayOpenLink(Uri.parse(link), desktop: true);
    expect(may('C:/Tools/setup.exe'), isFalse);
    expect(may('C:/Notes/Plan.pdf'), isTrue);
    expect(may('file:///C:/Notes/tool.exe'), isFalse);
    expect(may('file:///C:/Notes/tool%2Eexe'), isFalse);
    expect(may('shell:startup'), isFalse);
    expect(may('javascript:alert(1)'), isFalse);
    expect(windowsFileOf(Uri.parse('C:/Notes/My%20Plan.pdf')), 'c:/Notes/My Plan.pdf');
    expect(windowsFileOf(Uri.parse('file:///C:/Notes/Plan%20%232.pdf')), r'C:\Notes\Plan #2.pdf');
    expect(windowsFileOf(Uri.parse('https://example.com/a')), isNull);
  });

  test('a file on Windows is opened by its own path, whatever is in its name', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('noteduo/vault_access');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? told;
    messenger.setMockMethodCallHandler(channel, (call) async {
      told = call;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await openWindowsFile('C:/Notes/Plan #2.md'), isTrue);
    expect((told!.method, (told!.arguments as Map)['path']), ('open', r'C:\Notes\Plan #2.md'));
  });
}
