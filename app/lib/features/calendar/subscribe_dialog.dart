import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';

/// Subscribes to a calendar by its link (internal 1104, 1107): a field for the link (`webcal://`
/// or `https://`), fetched and read before it is kept, so one that isn't a calendar says why in
/// the dialog. Its colour: the first not taken by a calendar shown.
Future<void> subscribeToCalendar(BuildContext context, CalBook state) async {
  final edits = state.subscriptionEdits;
  if (edits == null) return;
  await showAppDialog<void>(
    context: context,
    builder: (_) => _SubscribeDialog(edits: edits, color: _freeColor(state)),
  );
}

/// The subscriptions' colours in the order they are given (after blue, the vault's own).
const _order = [
  CalColor.purple,
  CalColor.teal,
  CalColor.orange,
  CalColor.green,
  CalColor.cyan,
  CalColor.yellow,
  CalColor.red,
];

String _freeColor(CalBook state) {
  final taken = {for (final c in state.calendars.values) c.color};
  final subs = state.calendars.values.where((c) => c.kind == CalendarKind.subscription).length;
  return (_order.where((c) => !taken.contains(c.name)).firstOrNull ?? _order[subs % _order.length]).name;
}

class _SubscribeDialog extends StatefulWidget {
  const _SubscribeDialog({required this.edits, required this.color});

  final SubscriptionEdits edits;
  final String color;

  @override
  State<_SubscribeDialog> createState() => _SubscribeDialogState();
}

class _SubscribeDialogState extends State<_SubscribeDialog> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _subscribe() async {
    if (_busy || _link.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final why = await widget.edits.subscribe(_link.text, color: widget.color);
    if (!mounted) return;
    if (why == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = why;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: const Text('Subscribe to a Calendar'),
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap,
      children: [
        const Text(
          'Paste a calendar link (webcal:// or https://), often called an iCal address. Its events '
          'are read-only and show on every device that uses this vault.',
        ),
        FTextField(
          key: const Key('subscribe-link'),
          control: .managed(controller: _link),
          autofocus: true,
          enabled: !_busy,
          hint: 'webcal://…',
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          error: _error == null ? null : Text(_error!, key: const Key('subscribe-error')),
          onSubmit: (_) => _subscribe(),
        ),
      ],
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(
        key: const Key('subscribe-done'),
        label: 'Subscribe',
        primary: true,
        busy: _busy,
        onPress: _subscribe,
      ),
    ],
  );
}
