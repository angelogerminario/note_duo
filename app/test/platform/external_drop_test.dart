// Drops from other apps: the native view's `noteduo/drop` messages go to the deepest enabled
// region under the point; a disabled one passes them to the region around it; hover enters and
// leaves as the drag moves.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/external_drop.dart';

/// Sends `noteduo/drop`'s [method] as the native drop view would.
Future<void> sendDrop(WidgetTester t, String method, [Map<String, Object?>? args]) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    ExternalDropHost.channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
    (_) {},
  );
  await t.pump();
}

/// A drop of one PNG at [at].
Map<String, Object?> pngDrop(Offset at) => {
  'x': at.dx,
  'y': at.dy,
  'files': [
    {
      'bytes': Uint8List.fromList([1, 2]),
      'extension': 'png',
      'image': true,
    },
  ],
};

void main() {
  testWidgets('a drop goes to the deepest enabled region under it', (t) async {
    final log = <String>[];
    var innerOn = true;
    late StateSetter set;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ExternalDropHost(
          child: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return ExternalDropRegion(
                onDrop: (d, _) async => log.add('outer ${(await d.readFiles()).length}'),
                onOver: (_) => log.add('outer over'),
                onLeave: () => log.add('outer leave'),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ExternalDropRegion(
                    enabled: innerOn,
                    onDrop: (d, _) async => log.add('inner ${(await d.readFiles()).single.extension}'),
                    onOver: (_) => log.add('inner over'),
                    onLeave: () => log.add('inner leave'),
                    child: const SizedBox(width: 100, height: 100),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await sendDrop(t, 'over', {'x': 50, 'y': 50});
    await sendDrop(t, 'over', {'x': 300, 'y': 300});
    expect(log, ['inner over', 'inner leave', 'outer over']);
    log.clear();
    await sendDrop(t, 'drop', pngDrop(const Offset(50, 50)));
    expect(log, ['outer leave', 'inner png']);
    log.clear();
    set(() => innerOn = false);
    await t.pump();
    await sendDrop(t, 'drop', pngDrop(const Offset(50, 50)));
    expect(log, ['outer 1'], reason: 'a disabled region passes the drop on');
    log.clear();
    await sendDrop(t, 'drop', {'x': 50, 'y': 50, 'files': <Object?>[]});
    expect(log, isEmpty, reason: 'an empty drop is dropped');
  });

  test('a file dropped from Finder comes as its path, read only when its files are asked for', () async {
    final folder = Directory.systemTemp.createTempSync('drop_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/cat.png')..writeAsBytesSync([7, 8]);
    final drop = ExternalDrop.fromChannel(
      [
        {'path': file.path, 'extension': 'png', 'image': true, 'name': 'cat.png'},
        {'path': '${folder.path}/gone.png', 'extension': 'png', 'image': true, 'name': 'gone.png'},
      ],
      paths: [file.path, '${folder.path}/gone.png'],
    );
    file.writeAsBytesSync([9]); // not read yet
    expect(drop.hasFiles, isTrue);
    final files = await drop.readFiles();
    expect(files.single.bytes, [9]);
    expect(files.single.name, 'cat.png', reason: 'a file that is gone is left out');
    expect(drop.paths, hasLength(2));
  });
}
