// What Windows and Linux do their own way (internal 1331–1337): words, folders, picked folders,
// files in their own apps, the keys, and web views behind webview_flutter.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/editor_actions.dart';
import 'package:note_duo/platform/desktop_folders.dart';
import 'package:note_duo/platform/desktop_web_views.dart';
import 'package:note_duo/platform/file_dialogs.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/platform/folder_access.dart';
import 'package:note_duo/platform/system_words.dart';
import 'package:note_duo/services/desktop_home.dart';
import 'package:note_duo/shell/app_keys.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart' as flutter;
import 'package:webview_platform_interface/webview_platform_interface.dart' as desktop;

/// Runs [body] as [platform] would.
T _on<T>(TargetPlatform platform, T Function() body) {
  debugDefaultTargetPlatformOverride = platform;
  try {
    return body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  group('words', () {
    test('the device in hand is named: an iPad is no iPhone', () {
      String named(TargetPlatform platform, {bool tablet = false}) =>
          SystemWords(platform, tablet: tablet).deviceName;
      expect(
        [named(TargetPlatform.iOS), named(TargetPlatform.iOS, tablet: true), named(TargetPlatform.macOS)],
        ['iPhone', 'iPad', 'Mac'],
      );
      expect(named(TargetPlatform.android, tablet: true), 'tablet');
      expect(named(TargetPlatform.windows), 'computer');
    });

    test('each system’s own names; keys sync only on Apple’s', () {
      const windows = SystemWords(TargetPlatform.windows), linux = SystemWords(TargetPlatform.linux);
      const mac = SystemWords(TargetPlatform.macOS), android = SystemWords(TargetPlatform.android);
      expect([windows, linux, mac, android].map((s) => s.experimental), [true, true, false, false]);
      expect([windows.fileManager, linux.fileManager], ['File Explorer', 'your file manager']);
      expect(
        [windows.device, linux.device, mac.device, android.device],
        ['computer', 'computer', 'computer', 'device'],
      );
      expect([windows.syncsKeys, linux.syncsKeys, mac.syncsKeys], [false, false, true]);
      expect([windows.notifiesWhenClosed, linux.notifiesWhenClosed], [true, false]);
      for (final words in [windows, linux, android]) {
        expect('${words.keyStore}${words.keyStoreFailed}${words.cannotLock}', isNot(contains('Keychain')));
      }
    });
  });

  group('file dialogs', () {
    test('a Linux desktop without them says so; elsewhere the error is the dialog’s own', () async {
      Future<String?> broken() async => throw StateError('no portal');
      await _on(
        TargetPlatform.linux,
        () => expectLater(fileDialog(broken), throwsA(isA<FileDialogUnavailable>())),
      );
      await _on(TargetPlatform.windows, () => expectLater(fileDialog(broken), throwsStateError));
      expect(await _on(TargetPlatform.linux, () => fileDialog(() async => 'a')), 'a');
    });
  });

  group('folders', () {
    test('vaults in Documents › Note Duo, the app’s own data apart; paths with slashes', () {
      final windows = desktopDirectories(
        documents: r'C:\Users\Ada\Documents',
        support: r'C:\Users\Ada\AppData\Roaming\App',
        caches: r'C:\Users\Ada\AppData\Local\App',
        environment: const {'USERPROFILE': r'C:\Users\Ada'},
        windows: true,
      );
      expect(windows.documents, 'C:/Users/Ada/Documents/Note Duo');
      expect(windows.support, 'C:/Users/Ada/AppData/Roaming/App');

      String linux(String? documents) => desktopDirectories(
        documents: documents,
        support: '/home/ada/.local/share/app',
        caches: '/home/ada/.cache/app',
        environment: const {'HOME': '/home/ada'},
        windows: false,
      ).documents;
      expect(linux('/home/ada/Documenti'), '/home/ada/Documenti/Note Duo');
      // No Documents folder set: not a "Note Duo" loose in the home folder.
      expect(linux(null), '/home/ada/Documents/Note Duo');
      expect(linux('/home/ada'), '/home/ada/Documents/Note Duo');
    });

    test('a picked folder is its path; none picked, none opened', () async {
      Future<PickedFolder?> pick(String? path, {required bool windows}) =>
          PathFolderAccess(pickPath: () async => path, windows: windows).pick();
      final notes = await pick(r'D:\Work\Notes\', windows: true);
      expect((notes!.path, notes.name, notes.bookmark), ('D:/Work/Notes', 'Notes', 'D:/Work/Notes'));
      final drive = await pick(r'D:\', windows: true);
      expect((drive!.path, drive.name), ('D:/', 'D:'));
      expect((await pick('/home/ada/Notes', windows: false))!.name, 'Notes');
      expect(await pick(null, windows: false), isNull);
    });

    test('a folder gone since is unavailable, not empty', () {
      expect(const PathFolderAccess().open('/nowhere/at/all'), throwsA(isA<FolderUnavailable>()));
    });
  });

  group('files', () {
    test('a program is never started from a vault', () {
      for (final name in [
        'a.exe',
        'A.BAT',
        'x/y.lnk',
        'setup.msi',
        'trick.pdf.exe',
        'dots.exe. ',
        'n.desktop',
      ]) {
        expect(startsAProgram(name), isTrue, reason: name);
      }
      for (final name in ['a.pdf', 'b.zip', 'exe', 'notes.md', 'photo.png']) {
        expect(startsAProgram(name), isFalse, reason: name);
      }
    });

    test('a note’s file: link: this computer’s files only, and no program', () {
      bool may(String link, {bool desktop = true}) => mayOpenLink(Uri.parse(link), desktop: desktop);
      expect(may('https://example.com/setup.exe'), isTrue);
      expect(may('file:///C:/Users/Ada/Paper.pdf'), isTrue);
      expect(may('file:///C:/Windows/System32/cmd.exe'), isFalse);
      expect(may('file:///C:/Windows/System32/cmd%2Eexe'), isFalse);
      expect(may('file://server/share/Paper.pdf'), isFalse);
      expect(may('file:////server/share/Paper.pdf'), isFalse);
      expect(may('file:///Applications/Notes.app', desktop: false), isTrue);
    });
  });

  group('keys', () {
    SingleActivator plain(ShortcutActivator a) => a as SingleActivator;

    test('Ctrl on Windows and Linux, ⌘ elsewhere; their own habits for a few', () {
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        _on(platform, () {
          expect((AppKeys.newNote.control, AppKeys.newNote.meta), (true, false));
          expect((AppKeys.back.trigger, AppKeys.back.alt), (LogicalKeyboardKey.arrowLeft, true));
          expect((AppKeys.screen(1).alt, AppKeys.screen(1).control), (true, false));
          expect((AppKeys.tab(1).control, AppKeys.tab(1).alt), (true, false));
          expect(editorKeys.keys.map(plain).any((k) => k.meta), isFalse);
        });
      }
      _on(TargetPlatform.macOS, () {
        expect((AppKeys.newNote.control, AppKeys.newNote.meta), (false, true));
        expect(AppKeys.back.trigger, LogicalKeyboardKey.bracketLeft);
      });
    });

    test('no two commands share a key', () {
      for (final platform in TargetPlatform.values) {
        _on(platform, () {
          final keys = [
            ...[AppKeys.newNote, AppKeys.quickOpen, AppKeys.palette, AppKeys.newTab, AppKeys.closeTab],
            ...[AppKeys.reopenTab, AppKeys.back, AppKeys.forward, AppKeys.home, AppKeys.nextTab],
            ...[AppKeys.previousTab, AppKeys.sidebar, AppKeys.settings, AppKeys.find, AppKeys.findNext],
            ...[AppKeys.findPrevious, for (var i = 1; i <= 9; i++) AppKeys.tab(i)],
            ...[for (var i = 1; i <= 3; i++) AppKeys.screen(i)],
            ...editorKeys.keys.map(plain),
          ];
          final said = [for (final k in keys) (k.trigger, k.control, k.alt, k.shift, k.meta)];
          expect(said.toSet(), hasLength(said.length), reason: platform.name);
        });
      }
    });

    test('the same key is the same object: the Mac’s menus compare them', () {
      expect(AppKeys.settings, same(AppKeys.settings));
      expect(editorKeys, same(editorKeys));
    });
  });

  testWidgets('webview_flutter’s calls reach the desktop’s web view, and its events come back', (
    tester,
  ) async {
    final native = _Native();
    final before = WebViewPlatform.instance;
    WebViewPlatform.instance = DesktopWebViewPlatform(native);
    addTearDown(() {
      if (before != null) WebViewPlatform.instance = before;
    });
    final heard = <String>[];
    final controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.addJavaScriptChannel('App', onMessageReceived: (m) => heard.add('said ${m.message}'));
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) =>
            r.url.startsWith('https:') ? NavigationDecision.navigate : NavigationDecision.prevent,
        onPageFinished: (url) => heard.add('finished $url'),
        onWebResourceError: (e) => heard.add('failed ${e.errorType?.name} ${e.isForMainFrame}'),
      ),
    );
    await controller.loadRequest(Uri.parse('https://example.com/'));
    final page = native.controller, events = native.navigation;
    final download = await page.downloads!.onDownloadRequest(
      desktop.WebViewDownloadRequest(
        id: '1',
        url: 'https://example.com/setup.exe',
        supportedActions: desktop.WebViewDownloadAction.values.toSet(),
      ),
    );
    expect(download.action, desktop.WebViewDownloadAction.cancel, reason: 'a page saves no files');
    expect(page.calls, ['mode unrestricted', 'channel App', 'delegate', 'load https://example.com/']);

    page.channel!.onMessageReceived(const desktop.JavaScriptMessage(message: 'hello'));
    events.finished!('https://example.com/');
    events.failed!(
      const desktop.WebResourceError(
        errorCode: 14,
        description: 'gone',
        errorType: desktop.WebResourceErrorType.timeout,
        isForMainFrame: true,
      ),
    );
    expect(heard, ['said hello', 'finished https://example.com/', 'failed timeout true']);
    Future<desktop.NavigationDecision> ask(String url) async =>
        events.asked!(desktop.NavigationRequest(url: url, isMainFrame: true));
    expect(await ask('https://example.com/a'), desktop.NavigationDecision.navigate);
    expect(await ask('file:///etc/passwd'), desktop.NavigationDecision.prevent);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: WebViewWidget(controller: controller),
      ),
    );
    expect(find.text('the page'), findsOneWidget);
    expect(native.shown, same(page));
  });

  test('with no web view on the system, none is claimed', () {
    final before = flutter.WebViewPlatform.instance;
    if (before != null) return; // another test's
    installDesktopWebViews();
    expect(flutter.WebViewPlatform.instance, isNull);
  });
}

final class _Native extends desktop.WebViewPlatform {
  late _NativeController controller;
  late _NativeNavigation navigation;
  desktop.PlatformWebViewController? shown;

  @override
  desktop.PlatformWebViewController createPlatformWebViewController(
    desktop.PlatformWebViewControllerCreationParams params,
  ) => controller = _NativeController(params);

  @override
  desktop.PlatformNavigationDelegate createPlatformNavigationDelegate(
    desktop.PlatformNavigationDelegateCreationParams params,
  ) => navigation = _NativeNavigation(params);

  @override
  desktop.PlatformWebViewWidget createPlatformWebViewWidget(
    desktop.PlatformWebViewWidgetCreationParams params,
  ) {
    shown = params.controller;
    return _NativeView(params);
  }
}

final class _NativeController extends desktop.PlatformWebViewController {
  _NativeController(super.params) : super.implementation();

  final calls = <String>[];
  desktop.JavaScriptChannelParams? channel;

  desktop.WebViewDownloadDelegate? downloads;

  @override
  Future<void> setDownloadDelegate(desktop.WebViewDownloadDelegate? delegate) async => downloads = delegate;
  @override
  Future<void> setJavaScriptMode(desktop.JavaScriptMode mode) async => calls.add('mode ${mode.name}');
  @override
  Future<void> addJavaScriptChannel(desktop.JavaScriptChannelParams params) async {
    channel = params;
    calls.add('channel ${params.name}');
  }

  @override
  Future<void> setPlatformNavigationDelegate(desktop.PlatformNavigationDelegate handler) async =>
      calls.add('delegate');
  @override
  Future<void> loadRequest(desktop.LoadRequestParams params) async => calls.add('load ${params.uri}');
}

final class _NativeNavigation extends desktop.PlatformNavigationDelegate {
  _NativeNavigation(super.params) : super.implementation();

  desktop.NavigationRequestCallback? asked;
  desktop.PageEventCallback? finished;
  desktop.WebResourceErrorCallback? failed;

  @override
  Future<void> setOnNavigationRequest(desktop.NavigationRequestCallback callback) async => asked = callback;
  @override
  Future<void> setOnPageFinished(desktop.PageEventCallback callback) async => finished = callback;
  @override
  Future<void> setOnWebResourceError(desktop.WebResourceErrorCallback callback) async => failed = callback;
}

final class _NativeView extends desktop.PlatformWebViewWidget {
  _NativeView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const Text('the page');
}
