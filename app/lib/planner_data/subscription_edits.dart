import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../services/services.dart';
import 'feeds.dart';
import 'subscriptions.dart';

/// The open vault's [SubscriptionEdits]; null without one.
final subscriptionEditsProvider = Provider<SubscriptionEdits?>(
  (ref) => ref.watch(openVaultProvider.select((s) => s.value)) == null ? null : SubscriptionEdits(ref),
);

/// What the calendar does with its subscriptions (internal 1104–1106): subscribe to a link,
/// rename, recolour, unsubscribe (the vault's file: not in a vault that can't be written), and
/// fetch a feed again (on any).
final class SubscriptionEdits {
  SubscriptionEdits(this._ref);

  final Ref _ref;

  Subscriptions get _list => _ref.read(subscriptionsProvider.notifier);

  /// Whether the vault's list can change.
  bool get canEdit => _list.canEdit;

  /// Subscribes to [link] in [color]: its feed fetched and read first, so a link that isn't a
  /// calendar is never kept; named as the feed names itself, else by the link's host. Null when
  /// it worked, else why not, in words.
  Future<String?> subscribe(String link, {required String color}) async {
    final uri = feedUri(link);
    if (uri == null) return 'That isn’t a web address. Paste a link starting with webcal:// or https://.';
    final String text;
    final IcsFeed feed;
    try {
      text = await _ref.read(feedFetchProvider)(uri);
      feed = await _ref.read(feedReadProvider)(text, 'feed:new');
    } on FeedFailure catch (e) {
      return e.message;
    } on Object {
      return 'The calendar couldn’t be read.';
    }
    final id = _list.freshId();
    // Its copy first: opening the new subscription then finds it and fetches nothing again.
    await _ref.read(feedsProvider.notifier).keep(id, text);
    await _list.add(id: id, url: link.trim(), name: feed.name ?? uri.host, color: color);
    return null;
  }

  Future<void> rename(String id, String name) => _list.rename(id, name);
  Future<void> recolor(String id, String color) => _list.recolor(id, color);
  Future<void> unsubscribe(String id) => _list.remove(id);
  Future<void> refresh(String id) => _ref.read(feedsProvider.notifier).refresh(id);
}
