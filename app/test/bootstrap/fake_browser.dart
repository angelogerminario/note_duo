import 'package:flutter/widgets.dart';
import 'package:note_duo/platform/in_app_browser.dart';

/// The app's browser without a web view: [page] is the site it has open, which the test moves.
final class FakeInAppBrowser implements InAppBrowser {
  FakeInAppBrowser({this.supported = true});

  @override
  final bool supported;

  FakeBrowserPage? page;

  /// Which addresses the app keeps inside.
  late bool Function(Uri) stays;

  @override
  BrowserPage open(Uri site, {required bool Function(Uri) stays}) {
    this.stays = stays;
    return page = FakeBrowserPage(site);
  }
}

/// A site in [FakeInAppBrowser]: what it shows is what the test says.
final class FakeBrowserPage implements BrowserPage {
  FakeBrowserPage(Uri site)
    : state = ValueNotifier((page: site, progress: 0, canGoBack: false, failed: false));

  @override
  final ValueNotifier<BrowserState> state;

  int backs = 0, reloads = 0;
  bool disposed = false;

  /// The page is now [address], all loaded: as a site moves within itself, or a link does.
  void go(String address) {
    state.value = (page: Uri.parse(address), progress: 1, canGoBack: true, failed: false);
  }

  /// The page couldn't be reached.
  void fail() =>
      state.value = (page: state.value.page, progress: 1, canGoBack: state.value.canGoBack, failed: true);

  @override
  Widget view() => const SizedBox.expand();

  @override
  Future<void> back() async => backs++;

  @override
  Future<void> reload() async => reloads++;

  @override
  void dispose() {
    disposed = true;
    state.dispose();
  }
}
