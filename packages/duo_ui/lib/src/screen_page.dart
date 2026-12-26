import 'package:flutter/widgets.dart';

import 'screen_header.dart';

/// A screen's page (To-do's, Calendar's): its [header] over its [body]. On a phone
/// ([ScreenChrome.phone]) the title is large and the shell keeps room at the bottom for its bar of
/// screens.
class ScreenPage extends StatelessWidget {
  const ScreenPage({super.key, required this.header, required this.body});

  final Widget header, body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      header,
      Expanded(child: body),
    ],
  );
}
