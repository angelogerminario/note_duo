import 'dart:async';

import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// [name] as a GitHub repository's name: letters, digits, `.`, `_` and `-`, anything else a
/// `-` (as GitHub itself turns "My Notes" into "My-Notes"); "Notes" when nothing is left.
String repositoryName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-').replaceAll(RegExp('^[-.]+|-+\$'), '');
  return cleaned.isEmpty ? 'Notes' : cleaned;
}

/// A new GitHub repository (internal 1170): its name (the vault's, as GitHub
/// writes it), private unless switched off, and whether its notes are encrypted from the first
/// upload (a key is chosen next). [onCreate] does the work and answers an error's words, shown
/// under the form, or null.
class NewRepositoryForm extends StatefulWidget {
  const NewRepositoryForm({super.key, required this.name, required this.canEncrypt, required this.onCreate});

  /// The name suggested.
  final String name;

  /// Whether to offer encryption (an encrypted vault's key carries over by itself).
  final bool canEncrypt;

  final Future<String?> Function(String name, {required bool private, required bool encrypt}) onCreate;

  @override
  State<NewRepositoryForm> createState() => _NewRepositoryFormState();
}

class _NewRepositoryFormState extends State<NewRepositoryForm> {
  late final _name = TextEditingController(text: repositoryName(widget.name));
  var _private = true, _encrypt = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onCreate(
      repositoryName(_name.text.trim()),
      private: _private,
      encrypt: _encrypt,
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final typed = _name.text.trim();
    final shown = typed.isEmpty ? null : repositoryName(typed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 1.5,
      children: [
        FTextField(
          key: const Key('new-repo-name'),
          control: .managed(controller: _name),
          enabled: !_busy,
          label: const Text('Name'),
          description: shown == null || shown == typed ? null : Text('Created as “$shown”.'),
          autocorrect: false,
          prefixBuilder: (context, style, variants) =>
              FTextField.prefixIconBuilder(context, style, variants, const Icon(FLucideIcons.bookMarked)),
        ),
        SettingsSection(
          footer: widget.canEncrypt
              ? null
              : 'Your notes are encrypted with this vault’s key before they upload.',
          children: [
            SettingsSwitch(
              switchKey: const Key('new-repo-private'),
              icon: AppIcons.encrypted,
              title: 'Private',
              detail: 'Only you, and people you invite, can see it.',
              value: _private,
              onChanged: _busy ? null : (on) => setState(() => _private = on),
            ),
            if (widget.canEncrypt)
              SettingsSwitch(
                switchKey: const Key('new-repo-encrypt'),
                icon: FLucideIcons.shieldCheck,
                title: 'Encrypt the Notes',
                detail:
                    'Your notes are encrypted before they upload, so GitHub can’t read them. You choose the '
                    'key next.',
                value: _encrypt,
                onChanged: _busy ? null : (on) => setState(() => _encrypt = on),
              ),
          ],
        ),
        if (_error case final error?) ErrorAlert(title: 'Couldn’t create the repository', message: error),
        FButton(
          key: const Key('new-repo-create'),
          prefix: _busy ? const ButtonSpinner() : null,
          onPress: _busy || shown == null ? null : () => unawaited(_create()),
          child: const Text('Create Repository'),
        ),
      ],
    );
  }
}
