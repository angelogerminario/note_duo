// Drops from other apps: the native view's `noteduo/drop` messages go to the deepest enabled
// region under the point that wants them; hover enters and leaves as the drag moves; the answer to a
// hover says whether a drop there is taken; promised files follow the drop.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/external_drop.dart';

/// Sends `noteduo/drop`'s [method] as the native drop view would; what the app answers.
Future<Object?> sendDrop(WidgetTester t, String method, [Map<String, Object?>? args]) async {
  Object? answer;
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    ExternalDropHost.channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
    (reply) => answer = reply == null ? null : const StandardMethodCodec().decodeEnvelope(reply),
  );
  await t.pump();
  return answer;
}

/// A hover at [at] of [files] files and [folders] folders, or of text.
Map<String, Object?> dragAt(Offset at, {int files = 1, int folders = 0, bool text = false}) => {
  'x': at.dx,
  'y': at.dy,
  if (text) 'text': true else ...{'files': files, 'folders': folders},
};

/// A drop at [at] of files named [names], as data.
Map<String, Object?> filesDrop(Offset at, List<String> names) => {
  'x': at.dx,
  'y': at.dy,
  'files': [
    for (final name in names)
      {
        'bytes': Uint8List.fromList([1, 2]),
        'extension': name.split('.').last,
        'image': name.endsWith('.png'),
        'name': name,
      },
  ],
};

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

const _inner = Offset(50, 50), _outer = Offset(300, 300);

/// A region over the window and a smaller one at its corner, telling [log] what they get.
Widget _regions(
  List<String> log, {
  Key? key,
  bool innerOn = true,
  DropHint? Function(ExternalDrag drag)? inner,
  void Function(DropHint? hint)? onRefused,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: ExternalDropHost(
    key: key,
    label: (_, hint, _) => Text(hint.label),
    onTarget: (_) => log.add('target'),
    onRefused: (_, hint) => onRefused?.call(hint),
    child: ExternalDropRegion(
      hint: (_) => const DropHint('Outer'),
      onDrop: (d, _) async => log.add('outer ${(await d.content).files.length}'),
      onOver: (_, _) => log.add('outer over'),
      onLeave: () => log.add('outer leave'),
      child: Align(
        alignment: Alignment.topLeft,
        child: ExternalDropRegion(
          enabled: innerOn,
          hint: inner ?? (_) => const DropHint('Inner'),
          onDrop: (d, _) async {
            final content = await d.content;
            log.add('inner ${content.files.map((f) => f.extension).join(' ')}${content.text ?? ''}');
          },
          onOver: (_, _) => log.add('inner over'),
          onLeave: () => log.add('inner leave'),
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('a drop goes to the deepest enabled region under it', (t) async {
    final log = <String>[];
    await t.pumpWidget(_regions(log));
    expect(await sendDrop(t, 'over', dragAt(_inner)), isTrue);
    expect(find.text('Inner'), findsOneWidget);
    expect(await sendDrop(t, 'over', dragAt(_outer)), isTrue);
    expect(find.text('Outer'), findsOneWidget);
    expect(log, ['target', 'inner over', 'inner leave', 'target', 'outer over']);
    log.clear();
    await sendDrop(t, 'drop', pngDrop(_inner));
    expect(log, ['outer leave', 'inner png']);
    expect(find.text('Outer'), findsNothing);
    log.clear();
    await t.pumpWidget(_regions(log, innerOn: false));
    await sendDrop(t, 'drop', pngDrop(_inner));
    expect(log, ['outer 1'], reason: 'a disabled region passes the drop on');
    log.clear();
    await sendDrop(t, 'drop', {'x': 50, 'y': 50, 'files': <Object?>[]});
    expect(log, isEmpty, reason: 'an empty drop is dropped');
  });

  testWidgets('a place that refuses says why, is told of no hover and gets no drop', (t) async {
    final log = <String>[], refused = <DropHint?>[];
    await t.pumpWidget(
      _regions(
        log,
        inner: (drag) => drag.isText ? null : const DropHint.refused('Read-only'),
        onRefused: refused.add,
      ),
    );
    expect(await sendDrop(t, 'over', dragAt(_inner)), isFalse);
    expect(find.text('Read-only'), findsOneWidget);
    await sendDrop(t, 'drop', pngDrop(_inner));
    expect(log, isEmpty);
    expect(refused.single!.label, 'Read-only');
    expect(find.text('Read-only'), findsNothing);
    expect(
      await sendDrop(t, 'over', dragAt(_inner, text: true)),
      isTrue,
      reason: 'no hint: the one around it',
    );
    expect(find.text('Outer'), findsOneWidget);
    await sendDrop(t, 'exit');
    expect(find.text('Outer'), findsNothing);
  });

  testWidgets('files on their way reach the region when they come, those for nobody go', (t) async {
    final log = <String>[];
    await t.pumpWidget(_regions(log));
    await sendDrop(t, 'drop', {...dragAt(_inner, files: 2), 'id': 1});
    expect(log, isEmpty);
    await sendDrop(t, 'content', {'id': 7, 'files': <Object?>[]});
    expect(log, isEmpty);
    await sendDrop(t, 'content', {'id': 1, 'files': pngDrop(_inner)['files']});
    expect(log, ['inner png']);
  });

  testWidgets('a new host at the root keeps the drops when the old one goes', (t) async {
    final log = <String>[];
    await t.pumpWidget(_regions(log, key: const Key('a')));
    await t.pumpWidget(_regions(log, key: const Key('b')));
    await t.pump();
    await sendDrop(t, 'drop', pngDrop(_inner));
    expect(log, ['inner png']);
  });

  test('a file from Finder comes as its path, a folder apart; a copy made for the drop is deleted', () async {
    final folder = Directory.systemTemp.createTempSync('drop_test');
    addTearDown(() => folder.existsSync() ? folder.deleteSync(recursive: true) : null);
    final kept = File('${folder.path}/cat.png')..writeAsBytesSync([7]);
    final copy = File('${folder.path}/copy/dog.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync([8]);
    final content = DropContent.fromChannel({
      'files': [
        {'path': kept.path, 'extension': 'png', 'image': true, 'name': 'cat.png'},
        {'path': copy.path, 'extension': 'png', 'image': true, 'temporary': true},
      ],
      'paths': [kept.path, '${folder.path}/Trip'],
    });
    expect(content.folders, ['${folder.path}/Trip']);
    expect(content.files.first.incoming(DateTime(2026)).name, 'cat.png');
    await content.discard();
    expect(kept.existsSync(), isTrue);
    expect(copy.parent.existsSync(), isFalse);
  });

  test('a name with folders in it is one name', () {
    final content = DropContent.fromChannel(filesDrop(Offset.zero, ['../../out.png', r'..\up.png']));
    for (final file in content.files) {
      expect(file.incoming(DateTime(2026)).relativePath, isNot(anyOf(contains('/'), contains(r'\'))));
    }
  });
}
