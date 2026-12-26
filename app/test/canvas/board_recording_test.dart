// Recordings on the board, on a fake vault with fake audio: the toolbar's record button (a phone's under ＋)
// starts one (the bar shows the time), a stroke drawn meanwhile keeps when, Stop adds the recording's card;
// its play button opens the player, a tap on the stroke jumps there, the player closes; the selection's Play.
import 'package:flutter/widgets.dart' show Key, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/recording/recording_files.dart';
import 'package:note_duo/platform/audio.dart';
import 'package:note_duo/workspace/workspace.dart';

import '../shell/support.dart';
import 'board_adding_test.dart' show openAdds;
import 'board_bar_test.dart' show at, docOf, map, path;
import 'board_ink_test.dart' show stroke;
import 'recording_fakes.dart';

void main() {
  testWidgets('record, draw, stop; play the card; a tap on the stroke jumps there; close', (tester) async {
    final recorder = FakeRecorder(), player = FakePlayer(), files = FakeRecordingFiles();
    await pumpNoteDuo(
      tester,
      await hostWith({'Map.canvas': map}),
      alphaOpen(),
      overrides: [
        audioPortsProvider.overrideWithValue((recorder: () => recorder, player: () => player)),
        recordingFilesProvider.overrideWithValue(files),
      ],
    );
    tabsOf(tester).open(CanvasDestination(path));
    await tester.pumpAndSettle();
    final s = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    s.viewport.set(1, const Offset(100, 100));
    await tester.pump();

    await openAdds(tester); // a phone's Record is under ＋ (internal 1187)
    await tester.tap(find.byKey(const Key('canvas-record')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700)); // the bar's morph
    expect(find.byKey(const Key('canvas-add-back')), findsNothing, reason: 'back to the tools');
    expect(recorder.path, startsWith('/scratch/recording-'));
    expect(find.byKey(const Key('recording-bar')), findsOneWidget);
    expect(find.byKey(const Key('recording-time')), findsOneWidget);

    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await tester.pump();
    await stroke(tester, 0, 500);
    final drawing = docOf(s).nodes.singleWhere((n) => n.isInk);
    final id = drawing.ink!.strokes.single.recorded!.recording;

    await tester.tap(find.byKey(const Key('recording-stop')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(files.kept.single.$2, startsWith('Recording '));
    final card = docOf(s).node(id)!;
    expect((card.content as FileContent).path, startsWith('Attachments/Recording '));
    expect(card.frame.bottom, lessThan(500), reason: 'over the writing');
    expect(find.byKey(const Key('recording-bar')), findsNothing);

    await tester.tap(find.byKey(const Key('canvas-tool-select')));
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byKey(ValueKey('audio-play-$id'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect((player.opened, player.playing), ('/play/${(card.content as FileContent).path}', true));
    expect(find.byKey(const Key('player-bar')), findsOneWidget);
    expect(s.board.selection.isEmpty, isTrue, reason: 'the play button doesn’t select');

    player.report(const Duration(seconds: 4));
    await tester.tapAt(at(tester, 60, 500));
    await tester.pump();
    expect(player.sought, isNotEmpty, reason: 'jumped to the stroke');
    expect(player.sought.last.inSeconds, lessThan(4));
    expect(s.board.selection.isEmpty, isTrue);

    await tester.tap(find.byKey(const Key('player-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('player-bar')), findsNothing);
    expect(player.disposed, isTrue);

    // Selected, the card has Play.
    await tester.tapAt(at(tester, card.frame.left + 200, card.frame.top + 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(s.board.selection.nodes, {id});
    await tester.tap(find.byKey(const Key('canvas-play')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('player-bar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-close')));
    await tester.pump(const Duration(milliseconds: 400));
  });
}
