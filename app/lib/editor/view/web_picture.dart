import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import 'editor_styles.dart';
import 'embed_card.dart';

/// A picture from the web in a note: the [picture] where it may load ([WebContent]), else a card with its
/// site's name and, when the choice is to ask, the button that shows it.
class WebPicture extends ConsumerWidget {
  const WebPicture({super.key, required this.url, required this.picture, required this.onOpen});

  final String url;
  final WidgetBuilder picture;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(webLoadsProvider(url))) return picture(context);
    final e = EditorStyles.of(context);
    final asks = ref.watch(WebContent.preference.provider) == WebContent.ask;
    final host = Uri.tryParse(url)?.host ?? '';
    return EmbedCard(
      icon: AppIcons.picture,
      title: host.isEmpty ? url : host,
      detail: 'Web picture',
      onOpen: onOpen,
      body: !asks
          ? null
          : Padding(
              padding: EdgeInsets.fromLTRB(e.gap * 1.25, 0, e.gap * 1.25, e.gap),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FButton(
                  key: const Key('show-web-picture'),
                  variant: FButtonVariant.outline,
                  mainAxisSize: MainAxisSize.min,
                  onPress: () => ref.read(webShownProvider.notifier).show(url),
                  child: const Text('Show Picture'),
                ),
              ),
            ),
    );
  }
}
