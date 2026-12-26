import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// In place of the open to-dos where there are none: a list all ticked ([finished]: the cat smiles),
/// or one with nothing in it. The one place for both, on the To-do screen and in the calendar.
class NoTodos extends StatelessWidget {
  const NoTodos({super.key, required this.finished});

  final bool finished;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: context.tokens.padding * 2),
    child: EmptyPage(
      picture: CatPicture(finished ? CatEyes.happy : CatEyes.open),
      title: finished ? 'All done' : 'Nothing to do',
    ),
  );
}
