import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority;

import 'days.dart';

/// What a quick entry says.
typedef QuickEntry = ({String title, LocalDate? due, TaskPriority priority});

/// What a quick entry ("Call the bank friday !") says: its words, a day from the words at its
/// end (today, tonight, tomorrow, a weekday: the next one, next week: next Monday; "on" or "by"
/// before them dropped), `!` for a flag and `!!` for an urgent one.
QuickEntry parseQuickAdd(String input, DateTime now) {
  var words = input.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  var priority = TaskPriority.normal;
  if (words.isNotEmpty && words.last.endsWith('!')) {
    final last = words.removeLast(), urgent = last.endsWith('!!');
    priority = urgent ? TaskPriority.highest : TaskPriority.high;
    // "friday!" too: the word without its mark.
    final word = last.substring(0, last.length - (urgent ? 2 : 1));
    if (word.isNotEmpty) words.add(word);
  }
  LocalDate? due;
  final today = dayOnly(now);
  String lower(int fromEnd) => words[words.length - fromEnd].toLowerCase();
  if (words.length >= 2 && lower(2) == 'next' && lower(1) == 'week') {
    due = localDateOf(addDays(today, 8 - today.weekday));
    words = words.sublist(0, words.length - 2);
  } else if (words.isNotEmpty) {
    final last = lower(1);
    final weekday = _weekdays.indexWhere((d) => last.length >= 3 && d.startsWith(last)) + 1;
    if (last == 'today' || last == 'tonight') {
      due = localDateOf(today);
    } else if (last == 'tomorrow') {
      due = localDateOf(addDays(today, 1));
    } else if (weekday > 0) {
      final ahead = (weekday - today.weekday + 7) % 7;
      due = localDateOf(addDays(today, ahead == 0 ? 7 : ahead));
    }
    if (due != null) words = words.sublist(0, words.length - 1);
  }
  if (due != null && words.length > 1 && const {'on', 'by'}.contains(words.last.toLowerCase())) {
    words = words.sublist(0, words.length - 1);
  }
  return (title: words.join(' '), due: due, priority: priority);
}

const _weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
