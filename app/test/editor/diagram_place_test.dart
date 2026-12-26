// A diagram's place: held as high as it was drawn last (remembered on this device), a mistake's
// card with a way to its source. Mock notes only.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/renderers/diagram_place.dart';
import 'package:note_duo/renderers/diagram_sizes.dart';
import 'package:note_duo/renderers/mermaid_look.dart';
import 'package:note_duo/renderers/mermaid_renderer.dart';
import 'package:note_duo/services/device_preferences.dart';

import '../layout_rules.dart';
import 'support.dart';

const source = 'graph TD\n  A --> B';
const note = 'Top\n\n```mermaid\n$source\n```\n\nBelow\n';
const mistaken = 'Top\n\n```mermaid\nbad\n```\n\nBelow\n';

/// Draws when told to ([slow]), or at once: 200 × 310.
final class SlowMermaid implements MermaidRenderer {
  SlowMermaid({this.slow = true});

  final bool slow;
  late final go = Completer<void>();

  @override
  MermaidImage? cached(String source, {required MermaidLook look, required double scale}) => null;

  @override
  Future<MermaidImage> render(String source, {required MermaidLook look, required double scale}) async {
    if (slow) await go.future;
    return source.contains('bad') ? throw const MermaidError('Parse error') : MermaidImage(png, 200, 310, 1);
  }
}

ProviderContainer containerOf(MemoryPreferencesStore store) {
  final c = ProviderContainer(overrides: [preferencesStoreProvider.overrideWith((ref) async => store)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  final slow = SlowMermaid();
  final store = MemoryPreferencesStore({
    'diagrams.sizes': {
      DiagramSizes.key(source): [200, 310],
    },
  });
  editorTest(
    'its place is as high as last time: nothing under it moves as the picture comes',
    note,
    overrides: [
      mermaidRendererProvider.overrideWithValue(slow),
      preferencesStoreProvider.overrideWith((ref) async => store),
    ],
    (t, h) async {
      await t.pumpAndSettle();
      expect(find.byType(DiagramPlace), findsOneWidget);
      expect(
        find.textContaining('graph TD', findRichText: true),
        findsNothing,
        reason: 'no source meanwhile',
      );
      final below = t.getTopLeft(find.text('Below', findRichText: true));
      slow.go.complete();
      await t.pumpAndSettle();
      expect(find.byType(DiagramPlace), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(t.getTopLeft(find.text('Below', findRichText: true)), below);
      expect(store.saves, 0, reason: 'the same size is no news');
      expect(h.editor.doc.text, note);
    },
  );

  final fast = SlowMermaid(slow: false);
  editorTest(
    'one that can’t be drawn is a card that says so; Edit goes to its source',
    mistaken,
    overrides: [mermaidRendererProvider.overrideWithValue(fast)],
    (t, h) async {
      await t.pumpAndSettle();
      expect(find.text('Can’t draw this diagram'), findsOneWidget);
      expect(find.text('Parse error'), findsOneWidget);
      final edit = find.byKey(const Key('diagram-edit'));
      expectHittable(t, edit);
      await t.tap(edit);
      await t.pumpAndSettle();
      expect(h.editor.hasFocus, isTrue);
      expect(h.editor.doc.selection.head, mistaken.indexOf('bad'));
    },
  );

  editorTest(
    'a note that can’t be changed offers no Edit',
    mistaken,
    readOnly: true,
    overrides: [mermaidRendererProvider.overrideWithValue(fast)],
    (t, h) async {
      await t.pumpAndSettle();
      expect(find.text('Can’t draw this diagram'), findsOneWidget);
      expect(find.byKey(const Key('diagram-edit')), findsNothing);
    },
  );

  test('sizes are kept for the next launch, the oldest dropped, and shrink with the column', () async {
    final store = MemoryPreferencesStore();
    final first = containerOf(store);
    final sizes = first.read(diagramSizesProvider);
    expect(sizes.heightIn('a', 400), DiagramSizes.unknown);
    for (var i = 0; i <= DiagramSizes.most; i++) {
      sizes.drawn('graph $i', Size(800, 100.0 + i));
    }
    await first.read(devicePreferencesProvider.notifier).flush();
    expect(store.saved!['diagrams.sizes'], hasLength(DiagramSizes.most));

    final next = containerOf(store);
    await next.read(devicePreferencesProvider.future);
    final again = next.read(diagramSizesProvider);
    expect(again.of('graph 0'), isNull);
    expect(again.of(' graph 200\n'), const Size(800, 300));
    expect(again.heightIn('graph 200', 400), 150);
    expect(again.heightIn('graph 200', 1000), 300);
  });

  test('a diagram is named by its title, else its kind', () {
    String name(String source) => diagramName(source).$2;
    expect(name('sequenceDiagram\n  A->>B: hi'), 'Sequence diagram');
    expect(name('%% a comment\nflowchart LR\n  A --> B'), 'Flowchart');
    expect(name('pie showData title Notes by folder\n "a": 1'), 'Notes by folder');
    expect(name('gantt\n  title The plan\n  section A'), 'The plan');
    expect(name('---\ntitle: Named\n---\ngraph TD'), 'Named');
    expect(name('what'), 'Diagram');
  });
}
