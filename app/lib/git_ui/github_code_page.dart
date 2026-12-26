import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/in_app_browser.dart';
import '../platform/web_pages.dart';

/// Opens GitHub's page for the sign-in's [code] inside the app ([GitHubCodePage]): a screen of its
/// own on a phone, a window in the app's on a big screen. It closes by itself once [done] comes
/// (GitHub has answered). Only where the platform has a web view ([InAppBrowser.supported]).
Future<void> openGitHubPage(
  BuildContext context, {
  required Uri page,
  required String code,
  required Future<void> done,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  Widget build(bool window) => GitHubCodePage(page: page, code: code, done: done, window: window);
  if (!fitsFloatingWindow(navigator.context)) {
    return navigator.push(screenRoute<void>(name: 'github-page', builder: (_) => build(false)));
  }
  return showFloatingWindow<void>(
    context: navigator.context,
    title: GitHubCodePage.title,
    name: 'github-page',
    size: const Size(720, 820),
    builder: (_) => build(true),
  );
}

/// GitHub's page with the code over it:
/// the code and Copy always in sight, Open in Browser for a sign-in the
/// app's view can't do (a passkey, the browser's own session). Staying in the app, the sign-in
/// keeps asking GitHub while the code is typed (internal 1308).
class GitHubCodePage extends ConsumerStatefulWidget {
  const GitHubCodePage({
    super.key,
    required this.page,
    required this.code,
    required this.done,
    this.window = false,
  });

  final Uri page;
  final String code;
  final Future<void> done;

  /// Whether it is in a window with a title and × of its own.
  final bool window;

  static const title = 'GitHub';

  /// The pages that open here: GitHub's own; any other site opens in the system's browser.
  static bool stays(Uri page) => page.host == 'github.com' || page.host.endsWith('.github.com');

  @override
  ConsumerState<GitHubCodePage> createState() => _GitHubCodePageState();
}

class _GitHubCodePageState extends ConsumerState<GitHubCodePage> {
  late final BrowserPage _page;
  var _copied = false;

  @override
  void initState() {
    super.initState();
    _page = ref.read(inAppBrowserProvider).open(widget.page, stays: GitHubCodePage.stays);
    unawaited(
      widget.done.then((_) {
        if (mounted) unawaited(Navigator.of(context).maybePop());
      }),
    );
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code)).catchError((Object _) {});
    if (mounted) setState(() => _copied = true);
  }

  void _inBrowser() {
    unawaited(ref.read(webPagesProvider).open(widget.page));
    unawaited(Navigator.of(context).maybePop());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final strip = Padding(
      padding: EdgeInsets.all(tokens.padding),
      child: Row(
        spacing: tokens.gap,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Your code', style: context.text.mutedSm),
                Text(
                  widget.code,
                  key: const Key('github-page-code'),
                  style: context.text.mono.copyWith(
                    fontSize: context.text.heading.fontSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          FButton(
            key: const Key('github-page-copy'),
            variant: .outline,
            size: .sm,
            mainAxisSize: .min,
            prefix: Icon(_copied ? FLucideIcons.check : AppIcons.copy),
            onPress: () => unawaited(_copy()),
            child: Text(_copied ? 'Copied' : 'Copy'),
          ),
        ],
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip,
        Expanded(
          child: KeyedSubtree(key: const Key('github-page-view'), child: _page.view()),
        ),
      ],
    );
    final browser = FButton(
      key: const Key('github-page-browser'),
      variant: .ghost,
      size: .sm,
      mainAxisSize: .min,
      onPress: _inBrowser,
      child: const Text('Open in Browser'),
    );
    if (widget.window) {
      return KeyedSubtree(
        key: const Key('github-page'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(right: tokens.padding),
              child: Align(alignment: Alignment.centerRight, child: browser),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }
    return FScaffold(
      key: const Key('github-page'),
      childPad: false,
      header: BandHeader(
        title: GitHubCodePage.title,
        closes: true,
        backKey: const Key('github-page-close'),
        onBack: () => Navigator.of(context).pop(),
        suffixes: [browser],
      ),
      child: body,
    );
  }
}
