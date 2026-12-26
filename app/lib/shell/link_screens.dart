import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/link_opener.dart';

/// Asks before a link opens another app ([linkQuestionProvider]), while a vault's screens are up.
class LinkScreens extends ConsumerStatefulWidget {
  const LinkScreens({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LinkScreens> createState() => _LinkScreensState();
}

class _LinkScreensState extends ConsumerState<LinkScreens> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(linkQuestionProvider, (_, question) {
      if (question != null) unawaited(_ask(question));
    });
  }

  Future<void> _ask(LinkQuestion question) async {
    final link = question.link.toString();
    final open = await askConfirm(
      context,
      id: 'open-link',
      title: 'Open this link in another app?',
      message: link.length > 300 ? '${link.substring(0, 300)}…' : link,
      action: 'Open',
    );
    question.answer(open: open);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
