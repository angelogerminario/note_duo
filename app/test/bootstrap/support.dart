import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart' show MemoryVaultKeyStore;
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/canvas/cards/web_page.dart';
import 'package:note_duo/git_ui/text_compare.dart';
import 'package:note_duo/ink/ink_environment.dart';
import 'package:note_duo/pdf/pdf_engine.dart';
import 'package:note_duo/platform/device_auth.dart';
import 'package:note_duo/platform/file_protection.dart';
import 'package:note_duo/platform/file_reveal.dart';
import 'package:note_duo/platform/key_files.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/platform/theme_files.dart';
import 'package:note_duo/platform/web_pages.dart';
import 'package:note_duo/platform/window_chrome.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:sync/sync.dart'
    show GitPhase, GitProgress, GitProgressCallback, GitException, GitId, GitVaultRequest, RemoteRefs;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../pdf/fake_pdf.dart';
import '../refusing_file_system.dart';

/// Vaults in memory with an inline index, so widget tests run in fake time.
final class FakeVaultHost implements VaultHost {
  final files = <String, MemoryFileSystem>{};

  /// The files the vaults opened can't change now (by path).
  bool Function(String path) refuses = (_) => false;

  /// While set, reading a file waits for it.
  Completer<void>? readGate;

  /// Ids and bookmarks whose vault fails to open.
  final failing = <String>{};
  final forgotten = <String>[];
  VaultRecord? nextPick;

  /// The vault keys on this "device" (the app's Keychain store in widget tests).
  final keys = MemoryVaultKeyStore();
  final known = MemoryKnownEncryption();
  var _created = 0;

  /// Git: what the remote has (branch → files), what the next git call throws, the clones
  /// asked for.
  Map<String, Map<String, String>> remoteBranches = {'main': {}};
  GitException? gitError;
  final clones = <GitVaultRequest>[];
  final connects = <(String, GitVaultRequest)>[];
  final disconnects = <String>[];
  Completer<void>? cloneGate;

  @override
  Future<VaultSession> open(VaultRecord record) async {
    if (failing.contains(record.id) || failing.contains(record.bookmark)) {
      throw VaultUnavailable('The folder “${record.name}” is gone.');
    }
    final fs = RefusingFileSystem(
      files.putIfAbsent(record.id, MemoryFileSystem.new),
      (path) => refuses(path),
      readsAfter: () => readGate?.future,
    );
    final vault = Vault(fs);
    final encryption = record.kind == VaultKind.git
        ? null
        : await openLocalEncryption(
            vault,
            fs,
            keys,
            known: known,
            id: record.id,
            fixed: record.kind == VaultKind.folder,
          );
    final config = await vault.bootstrap();
    final index = InlineIndexRunner.inMemory();
    final indexer = VaultIndexer(vault, index);
    unawaited(indexer.start().catchError((Object _) {}));
    return VaultSession(
      record: record,
      root: '/memory/${record.name}',
      vault: vault,
      config: config,
      index: index,
      indexer: indexer,
      encryption: encryption,
    );
  }

  @override
  Future<void> settleEncryption(VaultRecord record, {required bool keep}) =>
      answerEncryption(files[record.id]!, keys, known, record.id, keep: keep);

  @override
  Future<VaultRecord> createBuiltIn(String name, {bool mockNotes = false, Map<String, Object?>? look}) async {
    final record = VaultRecord(
      id: 'new${++_created}',
      kind: VaultKind.builtIn,
      name: name.trim(),
      folderName: name.trim(),
    );
    final fs = files[record.id] = MemoryFileSystem();
    if (look != null) {
      await fs.createFolder('.noteduo');
      await fs.write(VaultAppearance.path.value, utf8.encode(jsonEncode(look)));
    }
    if (mockNotes) {
      for (var i = 1; i <= 3; i++) {
        await fs.write('Note $i.md', utf8.encode('# Note $i\n[[Note ${i + 1}]]'));
      }
    }
    return record;
  }

  @override
  bool canPickFolder = true;

  @override
  Future<VaultRecord?> pickFolder() async => nextPick;

  @override
  Future<VaultRecord?> pickedAgain(VaultRecord picked, Iterable<VaultRecord> vaults) async {
    final known = vaults.where((v) => v.path != null && v.path == picked.path).firstOrNull;
    return known?.copyWith(bookmark: picked.bookmark);
  }

  @override
  Future<void> forget(VaultRecord record) async => forgotten.add(record.id);

  final filesDeleted = <String>[];

  @override
  Future<void> deleteFiles(VaultRecord record, {required List<VaultRecord> others}) async =>
      filesDeleted.add(record.id);

  @override
  Future<void> removeStaleCaches(Iterable<String> keep) async {}

  @override
  Future<RemoteRefs> gitBranches(GitVaultRequest request) async {
    if (gitError case final error?) throw error;
    return RemoteRefs({
      for (final branch in remoteBranches.keys) 'refs/heads/$branch': GitId('1' * 40),
    }, headTarget: remoteBranches.isEmpty ? null : 'refs/heads/${remoteBranches.keys.first}');
  }

  @override
  Future<VaultRecord> cloneGit(GitVaultRequest request, {GitProgressCallback? progress}) async {
    clones.add(request);
    progress?.call(const GitProgress(GitPhase.connecting));
    progress?.call(const GitProgress(GitPhase.downloading, completed: 2048));
    await cloneGate?.future;
    if (gitError case final error?) throw error;
    final name = request.url.split('/').last;
    final record = VaultRecord(id: 'git${++_created}', kind: VaultKind.git, name: name, folderName: name);
    final fs = files[record.id] = MemoryFileSystem();
    for (final MapEntry(:key, :value) in remoteBranches[request.branch ?? 'main']!.entries) {
      await fs.write(key, utf8.encode(value));
    }
    return record;
  }

  /// A built-in vault becomes a git one in place; a picked folder is copied to a new one.
  @override
  Future<VaultRecord> connectGit(
    VaultRecord record,
    GitVaultRequest request, {
    Vault? vault,
    GitProgressCallback? progress,
  }) async {
    connects.add((record.id, request));
    if (gitError case final error?) throw error;
    if (record.kind != VaultKind.folder) return record.copyWith(kind: VaultKind.git);
    final copy = VaultRecord(
      id: 'git${++_created}',
      kind: VaultKind.git,
      name: record.name,
      folderName: record.name,
    );
    files[copy.id] = files[record.id] ?? MemoryFileSystem();
    return copy;
  }

  @override
  Future<VaultRecord> disconnectGit(VaultRecord record) async {
    disconnects.add(record.id);
    return record.copyWith(kind: VaultKind.builtIn);
  }
}

const vaultA = VaultRecord(id: 'a', kind: VaultKind.builtIn, name: 'Alpha', folderName: 'Alpha');
const vaultB = VaultRecord(id: 'b', kind: VaultKind.builtIn, name: 'Beta', folderName: 'Beta');

/// A window wide enough for the sidebar's file tree: a phone's sidebar lists a folder's files as
/// rows and its folders as pages (internal 1057), the tree is a wider window's.
const treeWindow = Size(720, 1200);

/// The app on [host] and [store], in a phone-sized window ([size] in logical pixels). The
/// tabs are kept in [workspaces] (a fresh store when null), the device's preferences in
/// [preferences] (in memory; none given: the first setup is over), git accounts in [accounts] (in
/// memory) and token checks by [tokenCheck] (none: no network); [signIn] turns Sign in with GitHub
/// on (a fake device flow), [sync] stands for the open vault's git sync. A compact window opens on the page (the
/// app's own launch state, internal 1089), or with [sidebarFirst] on the drawer over it. PDFs open
/// through [pdf] (default: two blank pages; PDFium's worker never answers in fake time).
Future<void> pumpNoteDuo(
  WidgetTester tester,
  FakeVaultHost host,
  MemoryVaultRegistryStore store, {
  MemoryWorkspaceStore? workspaces,
  MemoryPreferencesStore? preferences,
  Size size = const Size(590, 1200),
  bool sidebarFirst = false,
  GitAccountStore? accounts,
  GitTokenCheck? tokenCheck,
  GitHubDeviceFlow? signIn,
  bool oauthApp = false,
  GitHubRepoLister? repos,
  VaultSync? sync,
  KeyFiles? keyFiles,
  ThemeFiles? themeFiles,
  DeviceAuth? auth,
  FileProtection? protection,
  ErrorLog? errorLog,
  WindowChrome? chrome,
  FileReveal? reveal,
  PdfEngine? pdf,
  FakeWebPages? pages,
  WebFetch? web,
  Notifications notifications = const NoNotifications(),
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        vaultRegistryStoreProvider.overrideWith((ref) async => store),
        vaultHostProvider.overrideWith((ref) async => host),
        workspaceStoreProvider.overrideWith((ref) async => workspaces ?? MemoryWorkspaceStore()),
        preferencesStoreProvider.overrideWith(
          (ref) async => preferences ?? MemoryPreferencesStore(const {'setup.step': 'done'}),
        ),
        webViewsProvider.overrideWithValue(false), // no web views in widget tests
        // No Keychain and no network in widget tests.
        gitAccountsProvider.overrideWith((ref) async => accounts ?? GitAccountStore.memory()),
        gitTokenCheckProvider.overrideWithValue(tokenCheck ?? (host, token) async => null),
        // Sign in with GitHub only with a fake device flow.
        // (an OAuth App has no page to install it from).
        gitHubAppProvider.overrideWithValue(
          GitHubApp(
            clientId: signIn == null ? '' : (oauthApp ? 'Ov23test' : 'Iv23test'),
            page: oauthApp ? '' : 'https://github.com/apps/note-duo',
          ),
        ),
        gitHubReposProvider.overrideWithValue(repos ?? const FakeRepoLister([])),
        keyFilesProvider.overrideWithValue(keyFiles ?? FakeKeyFiles()),
        webPagesProvider.overrideWithValue((pages ?? FakeWebPages()).open),
        themeFilesProvider.overrideWithValue(themeFiles ?? FakeThemeFiles()),
        // No network: a download fails unless the test serves it ([web]); fonts aren't loaded.
        webFetchProvider.overrideWithValue(web ?? (uri) async => throw WebFetchFailure('No network: $uri')),
        fontRegisterProvider.overrideWithValue((family, files) async {}),
        vaultKeyStoreProvider.overrideWithValue(host.keys),
        deviceAuthProvider.overrideWithValue(auth ?? FakeDeviceAuth()),
        notificationsProvider.overrideWithValue(notifications),
        fileProtectionProvider.overrideWithValue(protection ?? FakeFileProtection()),
        // The error log in memory (no files in fake time).
        errorLogProvider.overrideWith((ref) async => errorLog ?? ErrorLog.memory()),
        if (signIn != null) gitHubSignInProvider.overrideWithValue(signIn),
        if (chrome != null) windowChromeProvider.overrideWithValue(chrome),
        // No file manager unless the test gives one (macOS and iOS variants would reach the channel).
        fileRevealProvider.overrideWithValue(reveal),
        // Compared at once: fake time never sees an isolate's answer.
        textCompareProvider.overrideWithValue(const TextCompare.inline()),
        if (sync != null) vaultSyncProvider.overrideWithValue(sync),
        pdfEngineProvider.overrideWithValue(pdf ?? FakePdfEngine(FakePdfSource())),
        inkEnvironmentProvider.overrideWith((ref) {
          final ink = InkEnvironment(); // no Pencil plugin in widget tests
          ref.onDispose(ink.dispose);
          return ink;
        }),
        if (sidebarFirst) shellProvider.overrideWith(_DrawerFirst.new),
        ...overrides,
      ],
      child: const NoteDuoApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Face ID that answers [succeeds] (no passcode when not [canAuthenticate]); [reasons] lists
/// what it was asked for.
final class FakeDeviceAuth implements DeviceAuth {
  FakeDeviceAuth({this.succeeds = true, this.hasPasscode = true});

  bool succeeds;
  bool hasPasscode;
  final reasons = <String>[];

  @override
  Future<Biometry> biometry() async => Biometry.faceID;

  @override
  Future<bool> canAuthenticate() async => hasPasscode;

  @override
  Future<bool> authenticate(String reason) async {
    reasons.add(reason);
    return succeeds;
  }
}

/// Data Protection that records what was asked ([calls]: the folder or the first file, and the
/// class) and sticks unless not [sticks].
final class FakeFileProtection implements FileProtection {
  FakeFileProtection({this.sticks = true});

  bool sticks;
  final calls = <(String, ProtectionClass)>[];

  @override
  bool get isSupported => true;

  @override
  Future<bool> protectFolder(String root, ProtectionClass protection) async {
    calls.add((root, protection));
    return sticks;
  }

  @override
  Future<void> protectFiles(List<String> paths, ProtectionClass protection) async {
    calls.add((paths.first, protection));
  }
}

/// A compact window with the sidebar's drawer open over the page.
class _DrawerFirst extends ShellNotifier {
  @override
  ShellState build() => const ShellState(compactSidebarShown: true);
}

/// Unmounts the app so the open vault closes and its watcher's timer stops.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

/// GitHub's repository list, from memory; the tokens it was asked with.
final class FakeRepoLister extends GitHubRepoLister {
  const FakeRepoLister(this.repos, [this.tokens]);

  final List<GitHubRepo> repos;
  final List<String>? tokens;

  @override
  Future<List<GitHubRepo>> list(String token, {int maxPages = 10}) async {
    tokens?.add(token);
    return repos;
  }
}

/// Web pages without a browser: the ones opened.
final class FakeWebPages {
  final opened = <Uri>[];

  Future<bool> open(Uri page) async {
    opened.add(page);
    return true;
  }
}

/// Key files without the system's pickers: [opening] is what Open returns; what was saved.
final class FakeKeyFiles implements KeyFiles {
  FakeKeyFiles([this.opening]);

  Uint8List? opening;
  final saved = <(String, Uint8List)>[];

  @override
  Future<Uint8List?> open() async => opening;

  @override
  Future<bool> save(String name, Uint8List bytes) async {
    saved.add((name, bytes));
    return true;
  }
}

/// Theme files without the system's pickers: [opening] is what Open returns; what was saved.
final class FakeThemeFiles implements ThemeFiles {
  FakeThemeFiles([this.opening]);

  ({String name, String text})? opening;
  final saved = <(String, String)>[];

  @override
  Future<({String name, String text})?> open() async => opening;

  @override
  Future<bool> save(String name, String text) async {
    saved.add((name, text));
    return true;
  }
}

/// A desktop runner that folds its title bar into the app's ([WindowChrome]): the Mac's
/// traffic lights end [end] points from the window's left; null, the app draws the buttons
/// (Windows, Linux). Records the calls the app makes.
class FakeWindowChrome implements WindowChrome {
  FakeWindowChrome({this.end = 71, this.keepsTitleBar = false});

  final double? end;
  final bool keepsTitleBar;
  final calls = <String>[];
  ({double height, double centerY})? laidOut;
  final _fullScreen = StreamController<bool>.broadcast();

  void setFullScreen(bool on) => _fullScreen.add(on);

  @override
  bool get supported => true;

  @override
  Future<WindowButtons?> layout({required double height, required double centerY}) async {
    laidOut = (height: height, centerY: centerY);
    if (keepsTitleBar) return null;
    final end = this.end;
    return end == null ? const WindowButtons() : WindowButtons(start: 17, end: end);
  }

  @override
  Future<void> dark(bool dark) async => calls.add(dark ? 'dark' : 'light');

  @override
  Future<void> drag() async => calls.add('drag');

  @override
  Future<void> doubleClick() async => calls.add('doubleClick');

  @override
  Future<void> minimize() async => calls.add('minimize');

  @override
  Future<void> maximize() async => calls.add('maximize');

  @override
  Future<void> close() async => calls.add('close');

  @override
  Stream<bool> get fullScreen => _fullScreen.stream;
}
