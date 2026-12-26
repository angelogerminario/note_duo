import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:vault/vault.dart';

import 'open_documents.dart';
import 'save_problems.dart';

/// An open document that says when it couldn't be saved. The edits stay in it, and the next edit,
/// any [flush] and its page's Try Again (`SaveProblemBanner`) try again.
mixin SaveFailures on ChangeNotifier implements OpenDocument {
  /// Whether it has edits its file should get and doesn't have yet.
  bool get unsaved;

  /// Why the last save failed; null once one works, or nothing is left to save.
  Object? get saveError => unsaved ? _saveError : null;
  Object? _saveError;
  StackTrace _stack = StackTrace.empty;

  /// Told of each save that fails ([keepUntilSaved]); `first`: the one before it didn't.
  void Function(Object error, StackTrace stack, {required bool first})? onSaveFailed;

  /// Told of each save that works: a page needn't be told of those, so listeners may not be.
  void Function()? onSaved;

  @protected
  void saveFailed(Object error, StackTrace stack) {
    final first = _saveError == null;
    _saveError = error;
    _stack = stack;
    onSaveFailed?.call(error, stack, first: first);
  }

  /// A save worked, or there was nothing left to save. Whether one had failed before.
  @protected
  bool saveWorked() {
    final failed = _saveError != null;
    _saveError = null;
    _seen = false;
    onSaved?.call();
    return failed;
  }

  /// The banners on screen that tell of it.
  final _tellers = <Object>{};

  /// Whether a page on screen would show a failed save.
  bool get isTold => _tellers.isNotEmpty;

  /// Whether a banner has shown the failure there is.
  var _seen = false;

  /// [banner] comes on screen, or leaves it.
  void tellsOn(Object banner, {required bool shown}) {
    if (shown) {
      _tellers.add(banner);
    } else if (_tellers.remove(banner)) {
      // Failed as its page left (the editor's last save), never shown there: told elsewhere.
      scheduleMicrotask(() {
        final error = saveError;
        if (error != null && !_seen && !isTold) onSaveFailed?.call(error, _stack, first: true);
      });
    }
  }

  /// A banner on screen shows the failure.
  void seen() => _seen = isTold;
}

/// Keeps [document] open for its provider's [ref] while it has unsaved edits, so closing its tab
/// can't lose them: it is still among the open documents, tried again with them, and there again
/// when it is opened. A failure no page shows is reported as [what] ([saveProblemsProvider]), and
/// so is the last one as the vault closes, when nothing will try again.
///
/// Called before the provider's own `onDispose`, which closes the document.
void keepUntilSaved(Ref ref, SaveFailures document, String Function(VaultPath path) what) {
  final problems = ref.read(saveProblemsProvider.notifier);
  KeepAliveLink? link;
  var closing = false, reported = false;
  void changed() {
    if (document.unsaved) {
      link ??= ref.keepAlive();
    } else {
      reported = false;
      link?.close();
      link = null;
    }
  }

  document
    ..addListener(changed)
    ..onSaved = changed
    ..onSaveFailed = (error, stack, {required first}) {
      final name = what(document.path);
      if (!reported && (closing || (first && !document.isTold))) {
        reported = true;
        problems.report(name, error, stack);
      } else if (first) {
        problems.log(name, error, stack);
      }
    };
  ref.onDispose(() {
    closing = true;
    document.removeListener(changed);
  });
}
