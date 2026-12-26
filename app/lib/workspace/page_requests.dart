import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts the times something asked to see the page: a page opened, a tab opened, reopened or
/// picked (not back, forward or closing a tab). The shell listens: in a compact window, where the
/// sidebar can cover the page, it brings the page back.
final pageRequestProvider = NotifierProvider<PageRequests, int>(PageRequests.new);

class PageRequests extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}
