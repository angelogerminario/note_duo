// The folded Duo's camera over its channel (internal 1273): its place now, then each one iOS
// tells (a Live Activity), and none from anything else.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show EdgeInsets;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/vertical_bar.dart';

const _channel = MethodChannel('noteduo/vertical_bar');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('the place now, then each one told', () async {
    messenger.setMockMethodCallHandler(_channel, (call) async => <double>[2, 2, 26, 84, 608]);
    final places = <CameraPlace>[];
    final listening = const ChannelVerticalBar().camera().listen(places.add);
    await pumpEventQueue();
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('camera', <double>[2, 2, 26, 161, 608])),
      null,
    );
    await pumpEventQueue();
    expect(places, const [
      CameraPlace(CameraEdge.trailing, EdgeInsets.fromLTRB(2, 26, 84, 608)),
      CameraPlace(CameraEdge.trailing, EdgeInsets.fromLTRB(2, 26, 161, 608)),
    ]);
    await listening.cancel();
  });

  test('no camera in a corner, no channel, an answer of another shape: none', () async {
    expect(CameraPlace.read(const <double>[0, 0, 0, 0, 0]), CameraPlace.none);
    expect(CameraPlace.read(null), CameraPlace.none);
    expect(CameraPlace.read(const <double>[2, 2]), CameraPlace.none);
    expect(CameraPlace.read(const <double>[1, 84, 26, 2, 608]).edge, CameraEdge.leading);
    final places = <CameraPlace>[];
    final listening = const ChannelVerticalBar().camera().listen(places.add);
    await pumpEventQueue();
    expect(places, isEmpty, reason: 'an older build has no channel: nothing to move for');
    await listening.cancel();
  });
}
