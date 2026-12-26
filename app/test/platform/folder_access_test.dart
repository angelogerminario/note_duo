// The `vault_access` channel's Dart side (folder_access.dart): what iOS, the Mac and Android
// (VaultAccess.kt, internal 1312) answer, and their refusals as the app's own message.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/folder_access.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('noteduo/vault_access');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) reply) => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return reply(call);
      });

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('a folder picked: its path, name and bookmark (Android: the path itself)', () async {
    const path = '/storage/emulated/0/Documents/notes';
    answer((_) => {'path': path, 'name': 'notes', 'bookmark': path});
    final picked = await const ChannelFolderAccess().pick();
    expect((picked!.path, picked.name, picked.bookmark), (path, 'notes', path));
  });

  test('cancelled: null', () async {
    answer((_) => null);
    expect(await const ChannelFolderAccess().pick(), isNull);
  });

  test('All files access refused: the system’s words, as the app’s FolderUnavailable', () async {
    answer((_) => throw PlatformException(code: 'denied', message: 'Note Duo needs All files access'));
    await expectLater(
      const ChannelFolderAccess().pick(),
      throwsA(
        isA<FolderUnavailable>().having((e) => e.message, 'message', 'Note Duo needs All files access'),
      ),
    );
  });

  test('opened by its bookmark, released by its token; a folder gone is FolderUnavailable', () async {
    answer(
      (call) => switch (call.method) {
        'open' => {'path': '/storage/emulated/0/notes', 'token': ''},
        _ => null,
      },
    );
    final grant = await const ChannelFolderAccess().open('/storage/emulated/0/notes');
    expect(grant.path, '/storage/emulated/0/notes');
    await grant.release();
    expect(calls.map((c) => c.method), ['open', 'release']);

    answer((_) => throw PlatformException(code: 'missing', message: 'There is no folder at x any more.'));
    await expectLater(const ChannelFolderAccess().open('x'), throwsA(isA<FolderUnavailable>()));
  });
}
