// What a vault's file or a note's link may never start on a computer (internal 1334, 1347).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/platform/link_opener.dart';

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

  test('the Mac is no exception; a link into another app asks first', () {
    for (final link in [
      'file:///Users/me/x.terminal',
      'file:///Applications/Notes.app',
      'file://server/a.pdf',
    ]) {
      expect(mayOpenLink(Uri.parse(link), desktop: true), isFalse, reason: link);
    }
    for (final link in [
      'https://example.com',
      'mailto:ada@example.com',
      'tel:123',
      'file:///a.pdf',
      'C:/a.pdf',
    ]) {
      expect(opensAtOnce(Uri.parse(link)), isTrue, reason: link);
    }
    for (final link in [
      'smb://server/a',
      'ssh://host',
      'shortcuts://run-shortcut?name=x',
      'obsidian://open',
    ]) {
      expect(opensAtOnce(Uri.parse(link)), isFalse, reason: link);
    }
  });

  test('a file that may run, or a link to a program, is one whatever its name', () {
    final folder = Directory.systemTemp.createTempSync('programs');
    addTearDown(() => folder.deleteSync(recursive: true));
    String file(String name, {bool runs = false}) {
      final path = (File('${folder.path}/$name')..writeAsStringSync('x')).path;
      if (runs) Process.runSync('chmod', ['+x', path]);
      return path;
    }

    expect(runsWhenOpened(file('tool', runs: true)), isTrue);
    expect(runsWhenOpened(file('tool.odd', runs: true)), isTrue);
    expect(runsWhenOpened(file('plan.pdf', runs: true)), isFalse, reason: 'as on a USB stick');
    expect(runsWhenOpened(file('README')), isFalse);
    final link = Link('${folder.path}/report.pdf')..createSync(file('a.command'));
    expect(runsWhenOpened(link.path), isTrue);
  }, skip: Platform.isWindows);

  test('the question about a link: a yes opens, a no and one asked over do not', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final questions = container.read(linkQuestionProvider.notifier);
    final first = questions.ask(Uri.parse('smb://a')), second = questions.ask(Uri.parse('smb://b'));
    expect(await first, isFalse);
    container.read(linkQuestionProvider)!.answer(open: true);
    expect(await second, isTrue);
    expect(container.read(linkQuestionProvider), isNull);
  });
}
