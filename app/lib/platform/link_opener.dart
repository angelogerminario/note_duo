import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_views.dart';

/// A link into another app (`obsidian://`, `smb://`), waiting for a yes: a note may come from anyone, and such
/// a link can do more there than show a page.
final class LinkQuestion {
  LinkQuestion(this.link);

  final Uri link;
  final _answer = Completer<bool>();

  void answer({required bool open}) {
    if (!_answer.isCompleted) _answer.complete(open);
  }
}

/// The question to ask now; `shell/link_screens.dart` shows it.
final linkQuestionProvider = NotifierProvider<LinkQuestions, LinkQuestion?>(LinkQuestions.new);

class LinkQuestions extends Notifier<LinkQuestion?> {
  @override
  LinkQuestion? build() => null;

  /// Whether [link] may open. One asked before and not answered is a no.
  Future<bool> ask(Uri link) async {
    state?.answer(open: false);
    final question = state = LinkQuestion(link);
    final open = await question._answer.future;
    if (ref.mounted && identical(state, question)) state = null;
    return open;
  }
}

/// Opens a note's or an event's link: a web page, a mail address, a phone number or a file at once, a link
/// into another app after asking. Whether something took it.
final linkOpenerProvider = Provider<Future<bool> Function(Uri link)>(
  (ref) => (link) async {
    if (!mayOpenLink(link)) return false;
    if (!opensAtOnce(link) && !await ref.read(linkQuestionProvider.notifier).ask(link)) return false;
    return openLink(link);
  },
);
