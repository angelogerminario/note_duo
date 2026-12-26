// A picture from the web loads as the settings say: by itself, once its button is pressed, or not at all;
// and not before the settings are read.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/view/link_host.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

const _url = 'https://example.com/a.png';
const _note = 'Top\n\n![a]($_url)\n\nEnd\n';

final class _WebLinks extends FakeLinks {
  @override
  Future<EmbedContent> embed(LinkTarget target) async => const ImageEmbed(_url, url: _url);
}

final class _LateStore implements PreferencesStore {
  final read = Completer<Map<String, Object?>?>();

  @override
  Future<Map<String, Object?>?> load() => read.future;
  @override
  Future<void> save(Map<String, Object?> json) async {}
}

void main() {
  final web = find.byWidgetPredicate(
    (w) => w is Image && w.image is CappedImage && (w.image as CappedImage).source is NetworkImage,
    skipOffstage: false,
  );
  final button = find.byKey(const Key('show-web-picture'), skipOffstage: false);

  void check(String name, String? choice, Future<void> Function(WidgetTester t) body) => editorTest(
    name,
    _note,
    links: _WebLinks(),
    overrides: [
      preferencesStoreProvider.overrideWith((ref) async => MemoryPreferencesStore({'web.content': ?choice})),
    ],
    (t, h) async {
      await t.pump();
      await t.pump();
      await body(t);
    },
  );

  check('it loads by itself unless told not to', null, (t) async {
    expect(web, findsOneWidget);
    expect(button, findsNothing);
  });

  check('Ask: a button loads it', 'ask', (t) async {
    expect(web, findsNothing);
    expect(find.text('example.com', skipOffstage: false), findsOneWidget);
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 300));
    expect(web, findsOneWidget);
    expect(button, findsNothing);
  });

  check('Never: its card, no button', 'never', (t) async {
    expect(web, findsNothing);
    expect(button, findsNothing);
    expect(find.text('Web picture', skipOffstage: false), findsOneWidget);
  });

  final late = _LateStore();
  editorTest(
    'nothing loads before the settings are read',
    _note,
    links: _WebLinks(),
    overrides: [preferencesStoreProvider.overrideWith((ref) async => late)],
    (t, h) async {
      await t.pump();
      await t.pump();
      expect(web, findsNothing);
      late.read.complete({'web.content': 'never'});
      await t.pump();
      await t.pump();
      expect(web, findsNothing);
    },
  );
}
