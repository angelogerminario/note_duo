import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';

/// The passwords typed for locked PDFs, in memory only: gone when the vault closes.
final pdfPasswordsProvider = NotifierProvider<PdfPasswords, Map<VaultPath, String>>(PdfPasswords.new);

class PdfPasswords extends Notifier<Map<VaultPath, String>> {
  @override
  Map<VaultPath, String> build() {
    ref.watch(openVaultProvider.select((s) => s.value?.vault));
    return const {};
  }

  void type(VaultPath path, String password) => state = {...state, path: password};
}

/// A locked PDF's card: its name and a field for its password; [wrong] once one didn't open it.
class PdfLockedCard extends ConsumerStatefulWidget {
  const PdfLockedCard({super.key, required this.path, required this.wrong, required this.opening});

  final VaultPath path;
  final bool wrong;

  /// A password is being tried.
  final bool opening;

  @override
  ConsumerState<PdfLockedCard> createState() => _PdfLockedCardState();
}

class _PdfLockedCardState extends ConsumerState<PdfLockedCard> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open() {
    if (_text.text.isEmpty || widget.opening) return;
    ref.read(pdfPasswordsProvider.notifier).type(widget.path, _text.text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, gap = tokens.gap;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.padding),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 400 * tokens.scaling),
          child: FCard(
            key: const Key('pdf-locked'),
            child: Padding(
              padding: EdgeInsets.all(tokens.padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: gap * 1.5,
                children: [
                  Icon(
                    AppIcons.encrypted,
                    size: 32 * tokens.scaling,
                    color: context.theme.colors.mutedForeground,
                  ),
                  Text(widget.path.stem, style: context.text.heading, textAlign: TextAlign.center),
                  Text(
                    'This PDF is locked with a password.',
                    style: context.text.mutedSm,
                    textAlign: TextAlign.center,
                  ),
                  FTextField(
                    key: const Key('pdf-password'),
                    control: .managed(controller: _text),
                    hint: 'Password',
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    error: widget.wrong && !widget.opening ? const Text('Wrong password') : null,
                    onSubmit: (_) => _open(),
                  ),
                  FButton(
                    key: const Key('pdf-password-open'),
                    onPress: widget.opening ? null : _open,
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
