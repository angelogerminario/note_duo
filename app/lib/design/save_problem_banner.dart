import 'package:flutter/widgets.dart';

import '../services/save_failures.dart';
import '../services/save_problems.dart';
import 'design.dart';

/// Over the top of a page: its [document] couldn't be saved, with Try Again, until a save works;
/// nothing else. [what]: "this note", as in [SaveProblem.what].
class SaveProblemBanner extends StatefulWidget {
  const SaveProblemBanner({super.key, required this.document, required this.what});

  final SaveFailures document;
  final String what;

  @override
  State<SaveProblemBanner> createState() => _SaveProblemBannerState();
}

class _SaveProblemBannerState extends State<SaveProblemBanner> {
  var _trying = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another screen over the page: it tells nobody then.
    widget.document.tellsOn(this, shown: TickerMode.valuesOf(context).enabled);
  }

  @override
  void didUpdateWidget(SaveProblemBanner old) {
    super.didUpdateWidget(old);
    if (old.document == widget.document) return;
    old.document.tellsOn(this, shown: false);
    widget.document.tellsOn(this, shown: TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    widget.document.tellsOn(this, shown: false);
    super.dispose();
  }

  Future<void> _tryAgain() async {
    setState(() => _trying = true);
    await widget.document.flush();
    if (mounted) setState(() => _trying = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.document,
    builder: (context, _) {
      final error = widget.document.saveError;
      if (error == null) return const SizedBox.shrink();
      widget.document.seen();
      return Center(
        heightFactor: 1,
        child: Semantics(
          liveRegion: true,
          child: ToolbarPill(
            key: const Key('save-problem-banner'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      SaveProblem(widget.what, error).words,
                      style: context.text.sm.copyWith(color: context.tokens.named.red),
                    ),
                  ),
                ),
                FButton(
                  key: const Key('save-try-again'),
                  variant: .ghost,
                  mainAxisSize: .min,
                  onPress: _trying ? null : _tryAgain,
                  child: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
