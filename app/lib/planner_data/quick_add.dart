import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show TaskPriority;
import 'package:planner/planner.dart';

import '../design/design.dart';
import 'today.dart';
import 'todo_edits.dart';
import 'todo_state.dart';

/// The field a to-do is typed in: words, then a day ("tomorrow", "friday", "next week") and `!` for
/// a flag ([parseQuickAdd]); what it understood shows under it as it is typed. Return adds it to
/// [list] (null: the first list; a vault without `To-do.md` gets the note, with an Inbox) and keeps
/// the field for the next. [day]: the to-do's when the words name none, [hint] in place of the usual
/// one.
class QuickAdd extends ConsumerStatefulWidget {
  const QuickAdd({super.key, this.list, this.day, this.hint});

  final TodoList? list;
  final DateTime? day;
  final String? hint;

  @override
  ConsumerState<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends ConsumerState<QuickAdd> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add(TodoEdits edits) async {
    final words = _text.text;
    final q = parseQuickAdd(words, ref.read(clockProvider)());
    if (q.title.isEmpty) return;
    final day = widget.day;
    final due = q.due ?? (day == null ? null : localDateOf(day));
    final added = edits.add(q.title, list: widget.list, due: due, priority: q.priority);
    _text.clear();
    _focus.requestFocus();
    // Not taken: the words are back to try again.
    if (!await added && mounted && _text.text.isEmpty) _text.text = words;
  }

  @override
  Widget build(BuildContext context) {
    final edits = writableTodos(ref);
    if (edits == null) return const SizedBox.shrink();
    final tokens = context.tokens, today = ref.watch(todayProvider);
    final q = parseQuickAdd(_text.text, ref.read(clockProvider)());
    final heard = [
      if (q.due case final due?) dayWords(dateOf(due), today),
      if (q.priority == TaskPriority.high) 'Flagged',
      if (q.priority == TaskPriority.highest) 'Urgent',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        FTextField(
          key: Key('quick-add-${widget.list?.title ?? upcomingView}'),
          control: .managed(controller: _text),
          focusNode: _focus,
          hint: widget.hint ?? 'Add a to-do',
          textInputAction: TextInputAction.done,
          prefixBuilder: (context, style, variants) => Padding(
            padding: const EdgeInsetsDirectional.only(start: 10),
            child: Icon(AppIcons.add, size: 16, color: context.theme.colors.mutedForeground),
          ),
          onSubmit: (_) => _add(edits),
        ),
        if (heard.isNotEmpty && q.title.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: tokens.gap),
            child: Text(
              '“${q.title}” · ${heard.join(' · ')}',
              key: const Key('quick-add-heard'),
              style: context.text.mutedXs,
            ),
          ),
      ],
    );
  }
}
