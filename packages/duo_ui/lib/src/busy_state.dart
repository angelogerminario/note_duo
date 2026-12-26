import 'package:flutter/widgets.dart';

/// One piece of work at a time on a page: [busy] while it runs (its buttons off, a spinner
/// in the one pressed), and what went wrong in [problem], in the words of `describe`.
mixin BusyState<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? problem;

  /// Runs [work] unless another is running, the last problem cleared: true when it finished,
  /// false when it failed (its [problem] shown) or didn't run.
  Future<bool> runBusy(
    Future<void> Function() work, {
    required String Function(Object error) describe,
  }) async {
    if (busy) return false;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await work();
      return true;
    } on Object catch (e) {
      if (mounted) setState(() => problem = describe(e));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
