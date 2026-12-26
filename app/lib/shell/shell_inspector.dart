import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../editor/document/note_document_provider.dart';
import '../features/files/picture_info.dart';
import '../features/links/links.dart';
import '../features/outline/outline.dart';
import '../features/terminal/terminal.dart';
import '../pdf/pdf_panel.dart';
import '../pdf/pdf_reader.dart';
import '../platform/terminal.dart' show shellHostProvider;
import '../services/services.dart' show openVaultIdProvider;
import '../workspace/workspace.dart';
import 'page_kind.dart';
import 'shell_state.dart';

/// The right side's panel (`AdaptiveShell`'s inspector): the active note's outline or its
/// links, by forui's tabs (internal FORUI L9), a PDF's contents and small pages, a picture's Info; other pages have
/// neither. A heading or a link picked shows the page again in a compact window. On computers a third tab, the vault's shell
/// (internal 1222), on every page.
enum InspectorTab { outline, links, terminal }

/// The inspector's tab, kept while the app runs (a compact inspector is rebuilt each time it
/// shows).
final inspectorTabProvider = NotifierProvider<InspectorTabChoice, InspectorTab>(InspectorTabChoice.new);

class InspectorTabChoice extends Notifier<InspectorTab> {
  @override
  InspectorTab build() {
    // Another vault starts on its outline: its shell isn't started unasked.
    ref.watch(openVaultIdProvider);
    return InspectorTab.outline;
  }

  void choose(InspectorTab tab) => state = tab;
}

class ShellInspector extends ConsumerWidget {
  const ShellInspector({super.key, required this.tab});

  final WorkspaceTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shell = ref.read(shellProvider.notifier);
    final choice = ref.watch(inspectorTabProvider),
        destination = tab.destination,
        kind = PageKind.of(destination),
        pdf = kind == PageKind.pdf,
        picture = kind == PageKind.picture;
    // A PDF without contents (known once it is open) has only its pages.
    final contents = pdf ? ref.watch(pdfContentsProvider(destination.path!)).value : null;
    final document = switch (destination) {
      NoteDestination(:final path) => ref.watch(noteDocumentProvider(path)).value,
      _ => null,
    };
    // Only the bar: the panel goes below, beside no swipe of its own (the compact inspector's
    // edge swipe stays the shell's). No × here: the page header's toggle shows and hides it;
    // a compact one also closes by a tap on the page beside it.
    // Phones and tablets have no shell: no Terminal tab (internal 1222).
    final tabs = [
      if (!pdf || (contents?.isNotEmpty ?? true)) InspectorTab.outline,
      // A picture has only its Info.
      if (!picture) InspectorTab.links,
      if (ref.watch(shellHostProvider) != null) InspectorTab.terminal,
    ];
    final shown = tabs.contains(choice) ? choice : tabs.first;
    // Another number of tabs is another bar: its controller keeps the number it began with.
    final bar = LayoutBuilder(
      key: const Key('inspector-tabs'),
      builder: (context, box) => FitTabs(
        key: ValueKey(tabs.length),
        width: box.maxWidth,
        index: tabs.indexOf(shown),
        onChange: (i) => ref.read(inspectorTabProvider.notifier).choose(tabs[i]),
        labels: [
          for (final t in tabs)
            (
              text: switch (t) {
                InspectorTab.outline =>
                  pdf
                      ? 'Contents'
                      : picture
                      ? 'Info'
                      : 'Outline',
                InspectorTab.links => pdf ? 'Pages' : 'Links',
                InspectorTab.terminal => 'Terminal',
              },
              key: Key('inspector-tab-${t.name}'),
            ),
        ],
      ),
    );
    final pad = context.tokens.padding, camera = MediaQuery.paddingOf(context).right;
    // Beside the Duo's camera, on its line; the panel under it runs to the screen's edge, as a page does.
    final header = Container(
      padding: EdgeInsets.only(right: math.max(0, camera - pad), bottom: context.theme.tabsStyle.spacing),
      constraints: BoxConstraints(minHeight: camera > 0 ? TopBand.heightOf(context) - pad : 0),
      alignment: camera > 0 ? Alignment.center : null,
      child: bar,
    );
    // Folded away (or under a phone's page) the lists are left out: they would be built again at each
    // key, unseen. The terminal stays: a program runs in it.
    final seen = TickerMode.valuesOf(context).enabled;
    final Widget body = switch ((document, shown)) {
      (_, InspectorTab.terminal) => SurfaceTheme(
        ThemeSurface.page,
        child: ColoredBox(color: context.tokens.color('background'), child: const TerminalPanel()),
      ),
      _ when !seen => const SizedBox.shrink(),
      _ when pdf => PdfPanel(
        path: destination.path!,
        reader: ref.watch(pdfReaderProvider(tab.current.id)),
        contents: shown == InspectorTab.outline,
        onPicked: shell.showPage,
      ),
      _ when picture => SingleChildScrollView(
        key: ValueKey(destination.path),
        padding: EdgeInsets.only(bottom: sideListEnd(context, context.tokens.padding)),
        child: PictureInfo(path: destination.path!, onOpened: shell.showPage),
      ),
      (null, _) when destination is! NoteDestination => Text(
        'Only notes have an outline and links',
        style: context.text.mutedSm,
      ),
      (null, _) => const SizedBox.shrink(),
      (final doc?, InspectorTab.outline) => OutlinePanel(document: doc, onJumped: shell.showPage),
      (final doc?, InspectorTab.links) => LinksPanel(path: doc.path, onOpened: shell.showPage),
    };
    // Down to the bottom edge: the panels keep the padding (and the home indicator's room)
    // at their list's end ([sideListEnd]).
    return Padding(
      key: const Key('inspector'),
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap,
        children: [
          header,
          // The terminal fills the panel, down to its foot.
          if (shown == InspectorTab.terminal)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: pad),
                child: body,
              ),
            )
          else
            Flexible(child: body),
        ],
      ),
    );
  }
}
