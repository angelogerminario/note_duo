import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart' show GitException;

import '../design/design.dart';
import '../platform/in_app_browser.dart';
import '../platform/web_pages.dart';
import '../services/services.dart';
import 'git_words.dart';
import 'github_code_page.dart';

/// Sign in with GitHub (internal 132), GitHub's device flow: a code, shown and copied; "Open
/// GitHub" opens the page to paste it in, inside the app where it can (internal 1171); the
/// panel waits for the approval, closes that page, then saves the account and hands it to
/// [onSignedIn]. Leaving the panel stops the wait. (No PKCE sign-in instead: GitHub's web flow
/// wants the app's secret even with PKCE, and an app can't keep one; internal 1171.)
class GitHubSignInPanel extends ConsumerStatefulWidget {
  const GitHubSignInPanel({super.key, required this.onSignedIn});

  final ValueChanged<GitAccount> onSignedIn;

  @override
  ConsumerState<GitHubSignInPanel> createState() => _GitHubSignInPanelState();
}

class _GitHubSignInPanelState extends ConsumerState<GitHubSignInPanel> {
  DeviceCode? _code;
  String? _error;

  /// Each attempt's number; a newer one (or leaving) stops the older one's wait.
  var _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_signIn());
  }

  /// GitHub has answered this attempt: the app's own GitHub page closes then.
  var _answered = Completer<void>();

  @override
  void dispose() {
    _attempt++;
    super.dispose();
  }

  void _again() {
    setState(() {
      _code = null;
      _error = null;
    });
    unawaited(_signIn());
  }

  Future<void> _signIn() async {
    final attempt = ++_attempt;
    final answered = _answered = Completer<void>();
    bool stale() => !mounted || attempt != _attempt;
    try {
      final flow = ref.read(gitHubSignInProvider);
      final page = ref.read(webPagesProvider);
      final code = await flow.start();
      if (stale()) return;
      setState(() => _code = code);
      unawaited(Clipboard.setData(ClipboardData(text: code.userCode)).catchError((Object _) {}));
      // GitHub's page, closed once GitHub has answered (approved, refused, expired).
      final tokens = await flow.poll(code, cancelled: stale).whenComplete(() {
        answered.complete();
        return page.close().catchError((Object _) {});
      });
      if (tokens == null || stale()) return;
      TokenInfo? info;
      try {
        info = await ref.read(gitTokenCheckProvider)('github.com', tokens.access);
      } on GitException {
        // Signed in all the same; the login shows up with the next sign-in.
      }
      final accounts = await ref.read(gitAccountsProvider.future);
      final account = await accounts.saveSignedIn(
        host: 'github.com',
        login: info?.login ?? 'GitHub',
        tokens: tokens,
      );
      if (!stale()) widget.onSignedIn(account);
    } catch (e) {
      if (!stale()) setState(() => _error = describeGitError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final code = _code;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        Text('Enter this code on GitHub to sign in.', style: context.text.mutedSm),
        if (_error case final error?) ...[
          ErrorAlert(title: 'You’re not signed in', message: error),
          FButton(
            key: const Key('github-sign-in-again'),
            variant: .outline,
            onPress: _again,
            child: const Text('Try Again'),
          ),
        ] else if (code == null)
          _waiting('Getting a code from GitHub…')
        else ...[
          _UserCode(code.userCode),
          FButton(
            key: const Key('github-open'),
            prefix: const Icon(FLucideIcons.externalLink),
            onPress: () => _openGitHub(code),
            child: const Text('Open GitHub'),
          ),
          _waiting('Waiting for you to approve on GitHub…'),
        ],
      ],
    );
  }

  /// GitHub's page with the code over it, inside the app where it has a web view (internal 1309);
  /// else the system's (Safari's or Chrome's sheet over the app).
  void _openGitHub(DeviceCode code) {
    if (!ref.read(inAppBrowserProvider).supported) {
      unawaited(ref.read(webPagesProvider).open(code.verificationUri));
      return;
    }
    unawaited(
      openGitHubPage(context, page: code.verificationUri, code: code.userCode, done: _answered.future),
    );
  }

  Widget _waiting(String text) => Row(
    spacing: context.tokens.gap,
    children: [
      const ButtonSpinner(),
      Expanded(child: Text(text, style: context.text.mutedSm)),
    ],
  );
}

/// The code to paste on GitHub: large, in the mono font, on a muted card (it is copied already).
class _UserCode extends StatelessWidget {
  const _UserCode(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap / 2,
      children: [
        Text('Your code (copied)', style: context.text.sm.semiBold),
        DecoratedBox(
          key: const Key('github-user-code'),
          decoration: BoxDecoration(
            color: theme.colors.muted,
            border: Border.all(color: theme.colors.border),
            borderRadius: theme.style.borderRadius.md,
          ),
          child: Padding(
            padding: EdgeInsets.all(context.tokens.padding),
            child: Text(
              code,
              textAlign: TextAlign.center,
              style: context.text.mono.copyWith(
                fontSize: context.text.heading.fontSize,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
