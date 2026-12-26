import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'editor_parts.dart' show PickerRow;

/// Adds a CalDAV account (internal 1128–1129): its kind (iCloud, Fastmail, Nextcloud, another
/// server), the server's address when the kind has none, the user name and an app password.
/// It signs in and finds the calendars before it is kept, so a wrong password or address
/// says why in the dialog.
Future<void> addCalDavAccount(BuildContext context, CalDavAccounts accounts) => showAppDialog<void>(
  context: context,
  builder: (_) => _AddAccount(accounts: accounts),
);

/// What each kind asks for: its user name's hint and where its app password is made.
({String user, String how}) _words(CalDavKind kind) => switch (kind) {
  CalDavKind.icloud => (
    user: 'Apple Account email',
    how:
        'Use an app-specific password, not your Apple Account’s. Create one at account.apple.com '
        '› Sign-In and Security › App-Specific Passwords.',
  ),
  CalDavKind.fastmail => (
    user: 'Fastmail address',
    how:
        'Use an app password with calendar access. Create one in Fastmail’s Settings › Privacy & '
        'Security › App passwords.',
  ),
  CalDavKind.nextcloud => (
    user: 'User name',
    how:
        'Enter your Nextcloud address, such as https://cloud.example.com. Use an app password '
        'from Settings › Security › Devices & sessions.',
  ),
  CalDavKind.other => (
    user: 'User name',
    how:
        'Enter the server’s CalDAV address (https). Use an app password if the server supports '
        'them.',
  ),
};

class _AddAccount extends StatefulWidget {
  const _AddAccount({required this.accounts});

  final CalDavAccounts accounts;

  @override
  State<_AddAccount> createState() => _AddAccountState();
}

class _AddAccountState extends State<_AddAccount> {
  final _server = TextEditingController(), _user = TextEditingController();
  final _password = TextEditingController();
  CalDavKind _kind = CalDavKind.icloud;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_server, _user, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final why = await widget.accounts.add(
      kind: _kind,
      server: _server.text,
      user: _user.text,
      password: _password.text,
    );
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
  Widget build(BuildContext context) {
    final words = _words(_kind);
    return AppDialog(
      title: const Text('Add a CalDAV Account'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap,
        children: [
          const Text(
            'Shows the account’s calendars on this device. Changes sync with its server. The '
            'password is stored in this device’s keychain.',
          ),
          TileGroup(
            children: [
              PickerRow(
                icon: FLucideIcons.cloud,
                label: 'Account',
                value: _kind.label,
                menu: () => [
                  FItemGroup(
                    children: [
                      for (final k in CalDavKind.values)
                        MenuAction(
                          key: Key('caldav-kind-${k.name}'),
                          title: k.label,
                          checked: k == _kind,
                          onPress: () => setState(() {
                            _kind = k;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          if (_kind.server == null)
            FTextField(
              key: const Key('caldav-server'),
              control: .managed(controller: _server),
              enabled: !_busy,
              hint: 'https://…',
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
          FTextField(
            key: const Key('caldav-user'),
            control: .managed(controller: _user),
            enabled: !_busy,
            hint: words.user,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
          ),
          FTextField.password(
            key: const Key('caldav-password'),
            control: .managed(controller: _password),
            enabled: !_busy,
            hint: 'App password',
            autofillHints: const [],
            textInputAction: TextInputAction.go,
            error: _error == null ? null : Text(_error!, key: const Key('caldav-error')),
            onSubmit: (_) => _add(),
          ),
          Text(words.how, key: const Key('caldav-how'), style: context.text.mutedSm),
        ],
      ),
      actions: [
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('caldav-add'),
          label: 'Add',
          primary: true,
          busy: _busy,
          onPress: _add,
        ),
      ],
    );
  }
}
