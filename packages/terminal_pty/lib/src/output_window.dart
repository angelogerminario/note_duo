import 'dart:async';
import 'dart:isolate';

/// How much a program may print ahead of who reads it: then it waits, as on any terminal. Without it,
/// endless output (`yes`) piled up faster than the screen could show it, and the app froze.
const outputAhead = 128 << 10;

/// The reading isolate's side: counts what it has sent and waits for it to be taken.
final class OutputWindow {
  OutputWindow() {
    _taken = StreamIterator(_inbox);
  }

  final _inbox = ReceivePort();
  late final StreamIterator<Object?> _taken;
  var _ahead = 0, _free = false;

  /// Told how many bytes were taken; null: nobody reads any more, wait no longer.
  SendPort get port => _inbox.sendPort;

  /// [count] bytes were sent: done when more may be.
  Future<void> sent(int count) async {
    _ahead += count;
    while (!_free && _ahead > outputAhead && await _taken.moveNext()) {
      if (_taken.current case final int taken) {
        _ahead -= taken;
      } else {
        _free = true;
      }
    }
  }

  void close() => _inbox.close();
}
