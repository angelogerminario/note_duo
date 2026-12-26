import 'dart:async' show unawaited;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show TaskReminder;
import 'package:planner/planner.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'planner_settings.dart';
import 'today.dart';
import 'todo_delete.dart';
import 'todo_editor_rows.dart';
import 'todo_edits.dart';
import 'todo_follow.dart';
import 'todo_reminder.dart';
import 'todo_row.dart' show shortLink;
import 'todo_state.dart';

/// Opens [todo] in a panel (a sheet on a phone, a window on a big screen), from the calendar and,
/// where it has no room for its details beside the list, the To-do screen (internal 1164):
/// [TodoEditor].
Future<void> editTodo(BuildContext context, Todo todo) => openScrollingPanel<void>(
  context,
  title: 'To-do',
  (close) => TodoEditor(todo: todo, close: close),
);

/// A new to-do in the same panel (the calendar's New To-do and its quick entry's More Options,
/// internal 1165): its words begun as [title], due on [due], in the list titled [listTitle]
/// (none: the first); written when Add is pressed, nothing if the panel is closed.
Future<void> newTodo(BuildContext context, {String title = '', String? listTitle, DateTime? due}) =>
    openScrollingPanel<void>(
      context,
      title: 'New To-do',
      (close) => TodoEditor(draft: (title: title, listTitle: listTitle, due: due), close: close),
    );

/// A to-do's words and, a row each as Settings', its day, its list, its flag, its reminder, its place
/// and link; its notes; Delete. In a panel ([editTodo], [newTodo]) or beside To-do's list ([beside]:
/// a × after its words). A change is written to `To-do.md` as it is made, the words, link, place and
/// notes when their field is left, the editor goes, or the app is left. What changes in the note
/// meanwhile shows here, except over words being typed.
class TodoEditor extends ConsumerStatefulWidget {
  const TodoEditor({super.key, this.todo, this.follow, this.draft, this.beside = false, required this.close})
    : assert((todo == null && follow == null) != (draft == null));

  /// The to-do edited, or [follow]'s; null for a new one, begun from [draft].
  final Todo? todo;

  /// Whoever shows it follows it too (the To-do screen's pick): changes made here are told there.
  final TodoFollow? follow;
  final ({String title, String? listTitle, DateTime? due})? draft;
  final bool beside;
  final VoidCallback close;

  @override
  ConsumerState<TodoEditor> createState() => _TodoEditorState();
}

class _TodoEditorState extends ConsumerState<TodoEditor> {
  /// The to-do as last seen. Null for a new one.
  late final TodoFollow? _follow = _isNew
      ? null
      : widget.follow ?? TodoFollow(widget.todo!, ref.read(todoFileProvider) ?? TodoFile(''));
  late Todo? _todo = _follow?.todo;

  late final _title = TextEditingController(text: _todo?.title ?? widget.draft?.title);
  late final _notes = TextEditingController(text: _todo?.notes ?? '');
  late final _link = TextEditingController(text: _todo?.link ?? '');
  late final _place = TextEditingController(text: _todo?.place ?? '');
  final _titleFocus = FocusNode(debugLabel: 'to-do words'), _notesFocus = FocusNode(debugLabel: 'notes');
  late final AppLifecycleListener _lifecycle;

  TodoEdits? _edits;
  bool _calendar = false, _gone = false;

  bool get _isNew => widget.draft != null;

  /// A new one's day, list (null: the draft's), flag and reminder, kept here until Add.
  late DateTime? _newDue = widget.draft?.due;
  int? _newList;
  TodoFlag _newFlag = TodoFlag.none;
  TaskReminder? _newReminder;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: _leaving, onHide: _leaving, onExitRequested: _beforeExit);
    if (_isNew) {
      // Add waits for words.
      _title.addListener(() => setState(() {}));
      return;
    }
    for (final focus in [_titleFocus, _notesFocus]) {
      focus.addListener(() {
        if (!focus.hasFocus && mounted) _save();
      });
    }
    ref.listenManual(todoFileProvider, (_, file) => _changed(file));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Closed, or another picked, with words not yet written: written once the tree is built again.
    final edits = _edits, follow = _follow, title = _title.text, details = _details;
    if (edits != null && !_gone && follow != null) {
      Future.microtask(() {
        if (!writeTyped(edits, follow, title, details)) keepTyped(edits, follow, title, details);
      });
    }
    for (final c in [_title, _notes, _link, _place]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  /// The app is left with the editor open: what was typed is written, the fields as they are (a link
  /// half typed waits: it would be a line of the notes).
  void _leaving() {
    final edits = _edits, follow = _follow;
    if (edits == null || follow == null || _gone) return;
    final (:link, :place, :notes) = _details;
    final whole = link == null || TodoFile.isLink(link);
    writeTyped(edits, follow, _title.text, (
      link: whole ? link : follow.todo.link,
      place: place,
      notes: notes,
    ));
  }

  /// The window closing: written to the file too. It closes whatever happens.
  Future<AppExitResponse> _beforeExit() async {
    try {
      _leaving();
      await ref.read(openVaultProvider).value?.saveAll().timeout(const Duration(seconds: 5));
    } on Object {
      // What couldn't be written now can't be later either.
    }
    return AppExitResponse.exit;
  }

  /// `To-do.md` changed (here, in its row or its note, by a sync): the fields nobody has typed in
  /// show it as it is now. Gone from it, what was typed is kept as a new to-do.
  void _changed(TodoFile? file) {
    // Opening again, or the vault closing: nothing said about the to-do.
    if (file == null || _gone) return;
    final was = _todo, now = _follow?.find(file);
    if (was != null && now == null) _lost(file);
    if (was != null && now != null) {
      for (final (field, before, after) in [
        (_title, was.title, now.title),
        (_link, was.link, now.link),
        (_place, was.place, now.place),
        (_notes, was.notes, now.notes),
      ]) {
        if (before != after && field.text.trim() == (before ?? '').trim()) field.text = after ?? '';
      }
    }
    setState(() => _todo = now);
  }

  void _lost(TodoFile file) {
    final edits = _edits, follow = _follow;
    _gone = true;
    if (edits == null || follow == null || file.text.trim().isEmpty) return;
    final title = _title.text, details = _details;
    // Once the note has told everyone of the change it is telling now.
    Future.microtask(() => keepTyped(edits, follow, title, details));
  }

  /// The link, place and notes as typed (empty: none).
  TypedDetails get _details {
    final link = _text(_link);
    return (link: link == null ? null : TodoFile.asLink(link), place: _text(_place), notes: _text(_notes));
  }

  static String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  /// [change] made to the to-do as `To-do.md` has it now.
  void _write(void Function(TodoEdits edits, Todo todo) change) {
    final edits = _edits, file = ref.read(todoFileProvider);
    final todo = file == null ? null : _follow?.find(file);
    if (edits != null && todo != null) change(edits, todo);
  }

  /// What was typed, written; then the fields say what the note does (a link that isn't one is a
  /// line of the notes there).
  void _save() {
    final edits = _edits, follow = _follow;
    if (edits == null || follow == null || _gone) return;
    writeTyped(edits, follow, _title.text, _details);
    final now = ref.read(todoFileProvider)?.findAgain(follow.todo);
    if (now == null) return;
    for (final (field, text) in [(_link, now.link), (_place, now.place), (_notes, now.notes)]) {
      if (field == _notes && _notesFocus.hasFocus) continue;
      if (field.text != (text ?? '')) field.text = text ?? '';
    }
  }

  void _due(DateTime? d) {
    setState(() => _calendar = false);
    _isNew
        ? setState(() => _newDue = d)
        : _write((edits, todo) => edits.setDue(todo, d == null ? null : localDateOf(d)));
  }

  /// A new one's list: picked here, else the draft's, else the first.
  int _listOf(List<TodoList> lists) =>
      _newList ?? lists.indexWhere((l) => l.title == widget.draft?.listTitle).clamp(0, lists.length);

  void _moveTo(int list, List<TodoList> lists) => _isNew
      ? setState(() => _newList = list)
      : _write((edits, todo) {
          _follow!.expect(title: todo.title, list: list);
          edits.move(todo, lists[list]);
        });

  void _remind(TaskReminder? r) =>
      _isNew ? setState(() => _newReminder = r) : _write((edits, todo) => edits.setReminder(todo, r));

  /// A new one written with all it was given, the panel closed.
  void _add() {
    final edits = _edits, title = _title.text.trim();
    if (edits == null || title.isEmpty) return;
    final lists = ref.read(todoFileProvider)?.lists ?? const <TodoList>[];
    final (:link, :place, :notes) = _details;
    unawaited(
      edits.add(
        title,
        list: lists.elementAtOrNull(_listOf(lists)),
        due: _newDue == null ? null : localDateOf(_newDue!),
        reminder: _newReminder,
        priority: _newFlag.priority,
        place: place,
        link: link,
        notes: notes,
      ),
    );
    widget.close();
  }

  /// Closed without adding it; asked first when there are words.
  void _cancel(BuildContext button) => [_title, _notes, _link, _place].any((c) => c.text.trim().isNotEmpty)
      ? askAtCancel(button, discard: 'Discard To-do', onDiscard: widget.close)
      : widget.close();

  /// Deleted, and the editor with it.
  void _delete() {
    _gone = true;
    final notices = Notices.of(context);
    _write((edits, todo) => deleteTodo(notices, edits, todo));
    widget.close();
  }

  @override
  Widget build(BuildContext context) {
    _edits = writableTodos(ref);
    final file = ref.watch(todoFileProvider) ?? TodoFile('');
    final todo = _todo;
    if (!_isNew && todo == null) {
      return Text(
        'This to-do is no longer in To-do.md. Unsaved text is kept there as a new one.',
        style: context.text.mutedSm,
      );
    }
    final due = _isNew ? _newDue : (todo!.due == null ? null : dateOf(todo.due!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.padding,
      children: [
        // The header's part takes no room of its own here.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isNew)
              PanelTitle(
                'New To-do',
                cancel: PanelAction('Cancel', _cancel, key: const Key('todo-cancel')),
                done: PanelAction(
                  'Add',
                  _title.text.trim().isEmpty || _edits == null ? null : (_) => _add(),
                  key: const Key('todo-add'),
                ),
              ),
            _words(todo),
          ],
        ),
        SettingsSection(children: _choices(file, todo, due)),
        SettingsSection(
          children: [
            TextRow(
              key: const Key('todo-place'),
              icon: AppIcons.place,
              title: 'Place',
              controller: _place,
              onDone: _save,
            ),
            TextRow(
              key: const Key('todo-link'),
              icon: AppIcons.link,
              title: 'Link',
              controller: _link,
              show: shortLink,
              keyboard: TextInputType.url,
              onDone: _save,
            ),
          ],
        ),
        NotesField(key: const Key('todo-notes'), controller: _notes, focus: _notesFocus),
        if (!_isNew) _deleteButton(),
      ],
    );
  }

  /// Its words, its check box before them; beside the list, a × after.
  Widget _words(Todo? todo) {
    final field = FTextField(
      key: const Key('todo-title'),
      control: .managed(controller: _title),
      focusNode: _titleFocus,
      hint: 'To-do',
      autofocus: _isNew,
      textInputAction: TextInputAction.done,
      onSubmit: (_) => _isNew ? _add() : _save(),
      onTapOutside: _isNew ? null : (_) => _titleFocus.unfocus(),
    );
    if (todo == null) return field;
    return Row(
      spacing: context.tokens.gap * 1.5,
      children: [
        FCheckbox(
          key: const Key('todo-details-check'),
          semanticsLabel: 'Done',
          value: todo.done,
          enabled: _edits != null,
          onChange: (_) => _write((edits, todo) => edits.toggle(todo)),
        ),
        Expanded(child: field),
        if (widget.beside)
          toolbarTip('Close', FButton.icon(
            key: const Key('todo-details-close'),
            variant: .ghost,
            semanticsLabel: 'Close',
            onPress: widget.close,
            child: const Icon(AppIcons.close),
          )),
      ],
    );
  }

  /// The day (and its calendar while picking one), the list, the flag and the reminder.
  List<Widget> _choices(TodoFile file, Todo? todo, DateTime? due) {
    final today = ref.watch(todayProvider), morning = ref.watch(notifyMorningPreference.provider);
    final flag = todo == null ? _newFlag : TodoFlag.of(todo);
    final reminder = todo == null ? _newReminder : todo.reminder;
    final list = todo?.list ?? _listOf(file.lists);
    return [
      DayRow(today: today, due: due, onChange: _due, onPick: () => setState(() => _calendar = true)),
      if (_calendar) DayCalendar(key: const Key('due-calendar'), today: today, due: due, onChange: _due),
      if (file.lists.isNotEmpty)
        SettingsChoice<int>(
          id: 'list',
          icon: FLucideIcons.list,
          title: 'List',
          value: list,
          values: [for (var i = 0; i < file.lists.length; i++) i],
          label: (i) => file.lists[i].title,
          itemId: (i) => file.lists[i].title,
          onChanged: (i) => _moveTo(i, file.lists),
        ),
      SettingsChoice<TodoFlag>(
        id: 'flag',
        icon: AppIcons.flag,
        title: 'Flag',
        value: flag,
        values: TodoFlag.values,
        label: (f) => f.label,
        itemId: (f) => f.name,
        onChanged: (f) => todo == null
            ? setState(() => _newFlag = f)
            : _write((edits, todo) => edits.setPriority(todo, f.priority)),
      ),
      SettingsSwitch(
        key: const Key('todo-remind'),
        icon: AppIcons.reminder,
        title: 'Remind Me',
        value: reminder != null,
        // On the morning of its day at first, or the next hour.
        onChanged: (on) => _remind(
          on
              ? firstReminder(
                  ref.read(clockProvider)(),
                  due: due == null ? null : localDateOf(due),
                  morning: morning,
                )
              : null,
        ),
      ),
      if (reminder != null) ReminderWhen(value: reminder, morning: morning, onChange: _remind),
    ];
  }

  /// A red bin in a small box, as an event's details have.
  Widget _deleteButton() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: DeleteButton(key: const Key('todo-delete'), onPress: _edits == null ? null : _delete),
  );
}
