import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show WikiTarget, blockSection, headingSection;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../platform/link_opener.dart';
import '../platform/pasteboard.dart';
import '../platform/photo_picker.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'model/editor_link.dart';
import 'view/link_host.dart';

/// The links of the note at [from], opened in the workspace: a wikilink resolves through the index
/// (Obsidian's shortest path rules) and opens at its heading or block; a missing note is created in
/// the new-note folder, as Obsidian does; a URL opens in the browser; a tag opens its page.
class WorkspaceLinks implements LinkHost {
  WorkspaceLinks(this._container, this.from);

  final ProviderContainer _container;
  final VaultPath from;

  @override
  bool operator ==(Object other) =>
      other is WorkspaceLinks && identical(other._container, _container) && other.from == from;

  @override
  int get hashCode => Object.hash(_container, from);

  VaultSession? get _session => _container.read(openVaultProvider).value;

  @override
  Future<void> open(LinkTarget target, {LinkPlace place = LinkPlace.here, Rect? Function()? link}) async {
    final destination = switch (target) {
      WikiLinkTarget(:final target) => await _wikiDestination(target),
      UrlLinkTarget(:final url) => await _launch(url),
      TagLinkTarget(:final tag) => TagDestination(tag),
      FootnoteLinkTarget() => null, // the editor shows its text
    };
    if (destination == null) return;
    final workspace = _container.read(workspaceProvider.notifier);
    final beside = switch (place) {
      LinkPlace.beside => true,
      // A heading of this same note scrolls to it; a tag's page is no note to lay beside.
      LinkPlace.tap =>
        _container.read(twoSidesProvider).tapsBeside &&
            target is WikiLinkTarget &&
            target.target.target.isNotEmpty,
      LinkPlace.here || LinkPlace.newTab => false,
    };
    if (beside) return workspace.openBeside(destination, from: _page, link: link);
    workspace.open(destination, newTab: place == LinkPlace.newTab, from: _page);
  }

  @override
  bool get hasRoomBeside => _container.read(twoSidesProvider).room;

  /// The page these links are in: where a phone's ‹ comes back to (internal 1218).
  Destination get _page => Destination.open(from, from.kind);

  @override
  Future<LinkPreview> preview(LinkTarget target) async {
    switch (target) {
      case UrlLinkTarget(:final url):
        return LinkPreview(url);
      case TagLinkTarget(:final tag):
        return LinkPreview('#$tag');
      case FootnoteLinkTarget(:final footnote):
        return LinkPreview('${footnote.number}', text: footnote.text);
      case WikiLinkTarget(:final target):
        final path = await _resolve(target);
        final session = _session;
        if (path == null || session == null) return LinkPreview(_name(target), missing: path == null);
        if (path.kind != VaultItemKind.note) return LinkPreview(path.name);
        try {
          return LinkPreview(path.stem, text: await session.vault.readText(path));
        } on Object {
          return LinkPreview(path.stem);
        }
    }
  }

  @override
  Future<Set<String>> missing(Set<String> targets) async {
    final session = _session;
    if (session == null) return const {};
    await session.indexer.settled(); // a vault's first scan: a note not read yet isn't missing
    return session.isClosed ? const {} : session.index.unresolved(targets, from: from);
  }

  @override
  Stream<void> get changes => _session?.index.changes ?? const Stream.empty();

  @override
  Future<EmbedContent> embed(LinkTarget target) async {
    final WikiTarget wiki;
    switch (target) {
      case UrlLinkTarget(:final url) when url.startsWith('http://') || url.startsWith('https://'):
        return ImageEmbed(url, url: url);
      case UrlLinkTarget(:final url):
        wiki = WikiTarget(url);
      case WikiLinkTarget(:final target):
        wiki = target;
      case TagLinkTarget(:final tag):
        return MissingEmbed('#$tag');
      case FootnoteLinkTarget(:final footnote):
        return MissingEmbed('${footnote.number}');
    }
    final path = await _resolve(wiki);
    final session = _session;
    final shown = [wiki.target, ?wiki.heading, if (wiki.blockId != null) '^${wiki.blockId}'].join(' › ');
    if (path == null || session == null) return MissingEmbed(shown);
    try {
      switch (path.kind) {
        case VaultItemKind.note:
          final text = await session.vault.readText(path);
          final part = switch (wiki) {
            WikiTarget(:final blockId?) => blockSection(text, blockId),
            WikiTarget(:final heading?) => headingSection(text, heading),
            _ => text,
          };
          return part == null ? MissingEmbed(shown) : NoteEmbed(path.stem, part);
        case VaultItemKind.image:
          return ImageEmbed(path.name, bytes: await session.vault.readBytes(path));
        case final kind:
          final fileKind = switch (kind) {
            VaultItemKind.pdf => FileEmbedKind.pdf,
            VaultItemKind.canvas => FileEmbedKind.canvas,
            VaultItemKind.audio => FileEmbedKind.audio,
            VaultItemKind.video => FileEmbedKind.video,
            _ => FileEmbedKind.other,
          };
          return FileEmbed(path.name, fileKind, path: path);
      }
    } on Object {
      return MissingEmbed(shown);
    }
  }

  @override
  Future<bool> canPasteFiles() async =>
      _container.read(noteActionsProvider)?.canWrite == true &&
      await _container.read(pasteboardProvider).hasFiles();

  @override
  Future<List<String>> pasteFiles() async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null || !actions.canWrite) return const [];
    return _save(await _container.read(pasteboardProvider).files());
  }

  @override
  Future<ImportResult> attach(List<OutsideFile> files) async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null) throw const VaultReadOnly();
    return actions.attachIncoming(files, beside: from);
  }

  Future<List<String>> _save(List<PastedFile> files) async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null || !actions.canWrite || files.isEmpty) return const [];
    final now = DateTime.now();
    final paths = await actions.saveAttachments([
      for (final f in files) (relativePath: f.fileName(now), bytes: f.bytes),
    ], beside: from);
    return [for (final p in paths) await linkTextOf(p)];
  }

  @override
  Future<List<String>> pickImages() async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null || !actions.canWrite) return const [];
    return _save(await _container.read(photoPickerProvider).pick());
  }

  @override
  bool get hasCamera => _container.read(photoPickerProvider).hasCamera;

  @override
  Future<List<String>> takePhoto() async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null || !actions.canWrite) return const [];
    return _save(await _container.read(photoPickerProvider).takePhoto());
  }

  @override
  Future<VaultPath?> newCanvas() async {
    final actions = _container.read(noteActionsProvider);
    if (actions == null || !actions.canWrite) return null;
    try {
      return await actions.createCanvas();
    } on VaultException {
      return null;
    }
  }

  @override
  Future<List<LinkSuggestion>> suggestCanvases(String query) async {
    final session = _session;
    if (session == null) return const [];
    final matcher = FuzzyMatcher(query.trim());
    final found = [
      for (final path in await session.index.allIndexedPaths())
        if (path.kind == VaultItemKind.canvas)
          if (matcher.score(path.stem) case final score?) (path, score),
    ]..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
    return [
      for (final (path, _) in found.take(50))
        LinkSuggestion(path.stem, await linkTextOf(path), detail: _folderOf(path)),
    ];
  }

  @override
  Future<void> openPath(VaultPath path) async =>
      _container.read(workspaceProvider.notifier).open(Destination.open(path, path.kind), from: _page);

  @override
  Future<String> linkTextOf(VaultPath path) async {
    final note = path.kind == VaultItemKind.note;
    final short = note ? path.stem : path.name;
    final found = await _session?.index.resolve(short, from: from);
    if (found == null || found == path) return short;
    return note ? path.value.replaceFirst(RegExp(r'\.md$', caseSensitive: false), '') : path.value;
  }

  @override
  Future<List<LinkSuggestion>> suggestLinks(String query) async {
    final notes = await _session?.index.quickSwitcher(query, limit: 12) ?? const <NoteSummary>[];
    return [
      for (final n in notes) LinkSuggestion(n.title, await linkTextOf(n.path), detail: _folderOf(n.path)),
    ];
  }

  @override
  Future<List<LinkSuggestion>> suggestTags(String query) async {
    final tags = await _session?.index.allTags() ?? const <TagCount>[];
    return [for (final t in rankTags(tags, query)) LinkSuggestion('#${t.tag}', t.tag, detail: '${t.count}')];
  }

  Future<Destination?> _wikiDestination(WikiTarget target) async {
    final anchor = switch (target) {
      WikiTarget(:final blockId?) => '^$blockId',
      WikiTarget(:final heading?) => heading,
      _ => null,
    };
    var path = await _resolve(target);
    if (path == null) {
      final actions = _container.read(noteActionsProvider);
      if (actions == null || !actions.canWrite) return null;
      final name = _name(target);
      path = await actions.createNote(title: name, body: '# $name\n\n');
    }
    return path.kind == VaultItemKind.note
        ? NoteDestination(path, anchor: anchor)
        : Destination.open(path, path.kind);
  }

  /// The note a wikilink points at; `[[#Heading]]` is this note.
  Future<VaultPath?> _resolve(WikiTarget target) async {
    if (target.target.isEmpty) return from;
    return _session?.index.resolve(target.target, from: from);
  }

  /// A missing note's name: the link's last path component (`[[Folder/Idea]]` → "Idea").
  static String _name(WikiTarget target) => target.target.split('/').last.replaceAll(RegExp(r'\.md$'), '');

  /// Opens [url] in the browser (a bare address gets `https://`), or the vault's file it names
  /// (`[Plan](Plan.md)`: it went to a website of that name).
  Future<Destination?> _launch(String url) async {
    if (!url.contains(':')) {
      final (address, anchor) = switch (url.indexOf('#')) {
        final i when i >= 0 => (url.substring(0, i), url.substring(i + 1)),
        _ => (url, null),
      };
      final path = await _fileNamed(address);
      if (path != null) {
        return path.kind == VaultItemKind.note
            ? NoteDestination(path, anchor: anchor == null || anchor.isEmpty ? null : anchor)
            : Destination.open(path, path.kind);
      }
      // A note's name is no website's.
      if (address.toLowerCase().endsWith('.md')) return null;
    }
    final uri = Uri.tryParse(url.contains(':') ? url : 'https://$url');
    if (uri != null) await _container.read(linkOpenerProvider)(uri);
    return null;
  }

  Future<VaultPath?> _fileNamed(String address) async {
    if (address.isEmpty || address.startsWith('www.')) return null;
    String name;
    try {
      name = Uri.decodeComponent(address);
    } on ArgumentError {
      name = address;
    }
    return _session?.index.resolve(name, from: from);
  }
}

/// [path]'s folder as shown under a suggestion (none at the vault's root).
String? _folderOf(VaultPath path) {
  final parent = path.parent;
  return parent == null || parent.isRoot ? null : parent.value;
}
