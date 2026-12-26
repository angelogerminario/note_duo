import 'package:flutter/widgets.dart';
import 'package:study/study.dart';

import '../design/design.dart';

/// How an answer looks (internal 1313): its words, icon and colour, the same on the buttons, a
/// card's record and the summary.
extension StudyAnswerLook on StudyAnswer {
  String get label => switch (this) {
    StudyAnswer.wrong => 'Wrong',
    StudyAnswer.almost => 'Almost',
    StudyAnswer.right => 'Right',
  };

  IconData get icon => switch (this) {
    StudyAnswer.wrong => FLucideIcons.x,
    StudyAnswer.almost => FLucideIcons.contrast,
    StudyAnswer.right => FLucideIcons.check,
  };

  Color color(BuildContext context) => switch (this) {
    StudyAnswer.wrong => context.tokens.named.red,
    StudyAnswer.almost => context.tokens.named.orange,
    StudyAnswer.right => context.tokens.named.green,
  };
}

extension CardStandingLook on CardStanding {
  /// After a count: "2 new".
  String get label => switch (this) {
    CardStanding.fresh => 'new',
    CardStanding.missed => 'missed',
    CardStanding.shaky => 'shaky',
    CardStanding.known => 'known',
  };

  /// On its own: a card's in the list.
  String get title => switch (this) {
    CardStanding.fresh => 'New',
    CardStanding.missed => 'Missed',
    CardStanding.shaky => 'Shaky',
    CardStanding.known => 'Known',
  };

  Color color(BuildContext context) => switch (this) {
    CardStanding.fresh => context.theme.colors.mutedForeground.withValues(alpha: 0.5),
    CardStanding.missed => context.tokens.named.red,
    CardStanding.shaky => context.tokens.named.orange,
    CardStanding.known => context.tokens.named.green,
  };
}

/// A dot of [color], [size] across.
class StudyDot extends StatelessWidget {
  const StudyDot(this.color, {super.key, this.size = 7});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final side = size * context.tokens.scaling;
    return Container(
      width: side,
      height: side,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// When [due] is, from [now], in words: "later today", "tomorrow", "in 3 days", "in 2 weeks",
/// "in 4 months" (days counted where the device is).
String dueWhen(DateTime due, DateTime now) {
  final from = now.toLocal(), to = due.toLocal();
  final days = DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
  return switch (days) {
    <= 0 => 'later today',
    1 => 'tomorrow',
    < 14 => 'in $days days',
    < 60 => 'in ${(days / 7).round()} weeks',
    _ => 'in ${(days / 30).round()} months',
  };
}
