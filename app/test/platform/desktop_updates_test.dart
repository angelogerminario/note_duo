// Windows' and Linux' updates behind the app's AppUpdates: what is said, the download page where the app
// can't replace itself, and the restart. The updater's own tests are in packages/self_update.
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart' show SimpleKeyPair;
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/app_updates.dart';
import 'package:note_duo/platform/desktop_updates.dart';
import 'package:self_update/self_update.dart';

void main() {
  test('the key is the one the Mac app trusts', () {
    final plist = File('macos/Runner/Info.plist').readAsStringSync();
    expect(
      plist,
      matches(RegExp('<key>SUPublicEDKey</key>\\s*<string>${RegExp.escape(updateKey)}</string>')),
    );
  });

  test('a build nobody packed doesn’t update itself', () async {
    final updates = DesktopAppUpdates(closeWindow: () async => fail('closed'));
    addTearDown(updates.dispose);
    expect(await updates.start(automatic: true), isFalse);
    await updates.check();
    await updates.install();
    await updates.restart();
  });

  group('against a server on this computer', () {
    late Directory temp;
    late HttpServer server;
    late SimpleKeyPair key;
    var closed = 0;
    final pages = <Uri>[];

    setUp(() async {
      closed = 0;
      pages.clear();
      temp = Directory.systemTemp.createTempSync('desktop_updates_');
      key = await DartEd25519().newKeyPair();
      final text = jsonEncode(
        UpdateRelease(
          target: 'linux-x64',
          version: '0.2.0',
          build: '202601020000',
          notes: '- Faster search',
          url: Uri.parse('https://example.com/note-duo.tar.gz'),
          size: 100,
          sha256: 'a' * 64,
        ).toJson(),
      );
      final signature = await DartEd25519().sign(utf8.encode(text), keyPair: key);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        request.response.write(feedText(signed: text, signature: base64.encode(signature.bytes)));
        request.response.close().ignore();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      temp.deleteSync(recursive: true);
    });

    Future<DesktopAppUpdates> started({required bool byHand}) async {
      final folder = '${temp.path}/note-duo';
      for (final name in ['note_duo', 'note_duo_update']) {
        File('$folder/$name').createSync(recursive: true);
      }
      final info = markPackage(
        folder,
        version: '0.1.0',
        build: '202601010000',
        target: 'linux-x64',
        packaged: byHand,
      );
      final public = base64.encode((await key.extractPublicKey()).bytes);
      final updates = DesktopAppUpdates(
        closeWindow: () async => closed++,
        openPage: (page) async {
          pages.add(page);
          return true;
        },
        updater: () async => SelfUpdater(
          app: InstalledApp(folder, info),
          feed: Uri.parse('http://127.0.0.1:${server.port}/feed'),
          publicKey: public,
          memory: File('${temp.path}/memory'),
          local: true,
        ),
      );
      addTearDown(updates.dispose);
      expect(await updates.start(automatic: false), isTrue);
      return updates;
    }

    test('a version found, as the app shows it; nothing ready, no restart', () async {
      final updates = await started(byHand: false);
      final found = updates.reports.firstWhere((r) => r.stage == UpdateStage.found);
      await updates.check();
      final report = await found;
      expect((report.version, report.build, report.notes), ('0.2.0', '202601020000', '- Faster search'));
      expect((report.size, report.byHand), (100, false));
      expect(report.checked, isNotNull);
      await updates.restart();
      expect(closed, 0);
    });

    test(
      'a package’s app with no folder of the user’s: its download page opens, and nothing is downloaded',
      () async {
        final updates = await started(byHand: true);
        final found = updates.reports.firstWhere((r) => r.stage == UpdateStage.found);
        await updates.check();
        expect((await found).byHand, isTrue);
        await updates.install();
        expect(pages.single.host, 'github.com');
        expect(temp.listSync(), hasLength(2), reason: 'the app and the time of the look');
      },
    );

    test('Android’s app: the browser gets the newer APK itself, for the phone to install', () async {
      final text = jsonEncode(
        UpdateRelease(
          target: 'android-arm64',
          version: '0.2.0',
          build: '202601020000',
          notes: '- Faster search',
          url: Uri.parse('https://example.com/note-duo.apk'),
          size: 100,
          sha256: 'a' * 64,
        ).toJson(),
      );
      final signature = await DartEd25519().sign(utf8.encode(text), keyPair: key);
      final feed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => feed.close(force: true));
      feed.listen((request) {
        request.response.write(feedText(signed: text, signature: base64.encode(signature.bytes)));
        request.response.close().ignore();
      });
      final public = base64.encode((await key.extractPublicKey()).bytes);
      final updates = DesktopAppUpdates(
        closeWindow: () async => closed++,
        openPage: (page) async {
          pages.add(page);
          return true;
        },
        updater: () async => SelfUpdater(
          app: InstalledApp.byHand(version: '0.1.0', build: '202601010000', target: 'android-arm64'),
          feed: Uri.parse('http://127.0.0.1:${feed.port}/feed'),
          publicKey: public,
          memory: File('${temp.path}/memory'),
          local: true,
        ),
      );
      addTearDown(updates.dispose);
      expect(await updates.start(automatic: false), isTrue);
      final found = updates.reports.firstWhere((r) => r.stage == UpdateStage.found);
      await updates.check();
      expect((await found).byHand, isTrue);
      await updates.install();
      expect(pages.single, Uri.parse('https://example.com/note-duo.apk'));
      await updates.restart();
      expect(closed, 0);
    });
  });
}
