import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// Settings › About › Error Log (internal 201): the errors Note Duo didn't expect, kept on
/// this device only; Copy puts them on the clipboard for a report, Clear empties the log.
class ErrorLogPage extends ConsumerStatefulWidget {
  const ErrorLogPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<ErrorLogPage> createState() => _ErrorLogPageState();
}

class _ErrorLogPageState extends ConsumerState<ErrorLogPage> {
  var _copied = false;

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => _copied = true);
    } on PlatformException {
      // No clipboard: the button stays as it was.
    }
  }

  Future<void> _clear() async {
    final log = await ref.read(errorLogProvider.future);
    await log.clear();
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final text = ref.watch(errorLogTextProvider).value ?? '';
    final count = ErrorLog.count(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        PanelTitle('Error Log', onBack: widget.onBack),
        if (count == 0)
          const EmptyPage(
            key: Key('error-log-empty'),
            picture: CatPicture(CatEyes.happy),
            title: 'No errors',
          )
        else ...[
          Text(
            count == 1 ? '1 error, only on this device' : '$count errors, newest last, only on this device',
            style: context.text.mutedNote,
          ),
          Row(
            spacing: gap,
            children: [
              FButton(
                key: const Key('error-log-copy'),
                variant: .outline,
                mainAxisSize: .min,
                prefix: Icon(_copied ? FLucideIcons.check : AppIcons.copy),
                onPress: () => unawaited(_copy(text)),
                child: Text(_copied ? 'Copied' : 'Copy'),
              ),
              FButton(
                key: const Key('error-log-clear'),
                variant: .outline,
                mainAxisSize: .min,
                prefix: const Icon(AppIcons.delete),
                onPress: () => unawaited(_clear()),
                child: const Text('Clear'),
              ),
            ],
          ),
          // The log in a card, scrolled on its own past a screenful.
          FCard(
            key: const Key('error-log-text'),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 480 * context.tokens.scaling),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(context.tokens.padding),
                child: Text(text.trimRight(), style: context.text.mono),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
