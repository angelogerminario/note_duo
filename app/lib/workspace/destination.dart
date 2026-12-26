import 'package:vault/vault.dart';

/// Something a tab can show (renamed so it doesn't clash with Flutter's `Route`).
sealed class Destination {
  const Destination();

  /// The default destination for a vault file of [kind].
  factory Destination.open(VaultPath path, VaultItemKind kind) => switch (kind) {
    VaultItemKind.note => NoteDestination(path),
    VaultItemKind.canvas => CanvasDestination(path),
    _ => FileDestination(path),
  };

  static const home = HomeDestination();

  /// The vault file shown, if any.
  VaultPath? get path => null;

  /// The tab title: a note's or canvas's name without the extension, a file's name, "Home",
  /// "#tag", "Trash".
  String get title;

  /// The same destination pointing at a moved file (itself when [move] doesn't touch it).
  Destination applying(PathMove move) => this;

  Map<String, Object?> toJson();

  /// Null for JSON this version doesn't know (a later app's destination, a bad path).
  static Destination? fromJson(Object? json) {
    if (json is! Map) return null;
    VaultPath? path() => switch (json['path']) {
      final String p => VaultPath.tryParse(p),
      _ => null,
    };
    switch (json['kind']) {
      case 'home':
        return home;
      case 'trash':
        return const TrashDestination();
      case 'tag':
        final tag = json['tag'];
        return tag is String && tag.isNotEmpty ? TagDestination(tag) : null;
      case 'note':
        final anchor = json['anchor'];
        return switch (path()) {
          final p? when !p.isRoot => NoteDestination(p, anchor: anchor is String ? anchor : null),
          _ => null,
        };
      case 'canvas':
        return switch (path()) {
          final p? when !p.isRoot => CanvasDestination(p),
          _ => null,
        };
      case 'file':
        return switch (path()) {
          final p? when !p.isRoot => FileDestination(p),
          _ => null,
        };
    }
    return null;
  }
}

/// A note, optionally scrolled to [anchor]: `"Heading"` (nested headings joined with `#`),
/// `"^block-id"`, or `"L12"` (zero-based line).
final class NoteDestination extends Destination {
  const NoteDestination(this.path, {this.anchor});

  @override
  final VaultPath path;
  final String? anchor;

  @override
  String get title => path.stem;

  @override
  Destination applying(PathMove move) => switch (move.destination(path)) {
    final p? => NoteDestination(p, anchor: anchor),
    null => this,
  };

  @override
  Map<String, Object?> toJson() => {'kind': 'note', 'path': path.value, if (anchor != null) 'anchor': anchor};

  @override
  bool operator ==(Object other) => other is NoteDestination && other.path == path && other.anchor == anchor;

  @override
  int get hashCode => Object.hash(NoteDestination, path, anchor);
}

final class CanvasDestination extends Destination {
  const CanvasDestination(this.path);

  @override
  final VaultPath path;

  @override
  String get title => path.stem;

  @override
  Destination applying(PathMove move) => switch (move.destination(path)) {
    final p? => CanvasDestination(p),
    null => this,
  };

  @override
  Map<String, Object?> toJson() => {'kind': 'canvas', 'path': path.value};

  @override
  bool operator ==(Object other) => other is CanvasDestination && other.path == path;

  @override
  int get hashCode => Object.hash(CanvasDestination, path);
}

/// An image, PDF or other attachment.
final class FileDestination extends Destination {
  const FileDestination(this.path);

  @override
  final VaultPath path;

  @override
  String get title => path.name;

  @override
  Destination applying(PathMove move) => switch (move.destination(path)) {
    final p? => FileDestination(p),
    null => this,
  };

  @override
  Map<String, Object?> toJson() => {'kind': 'file', 'path': path.value};

  @override
  bool operator ==(Object other) => other is FileDestination && other.path == path;

  @override
  int get hashCode => Object.hash(FileDestination, path);
}

/// The vault's home page; what a new tab shows.
final class HomeDestination extends Destination {
  const HomeDestination();

  @override
  String get title => 'Home';

  @override
  Map<String, Object?> toJson() => {'kind': 'home'};

  @override
  bool operator ==(Object other) => other is HomeDestination;

  @override
  int get hashCode => (HomeDestination).hashCode;
}

/// Notes carrying [tag] or a tag nested under it (`area/sub`, without the `#`).
final class TagDestination extends Destination {
  const TagDestination(this.tag);

  final String tag;

  @override
  String get title => '#$tag';

  @override
  Map<String, Object?> toJson() => {'kind': 'tag', 'tag': tag};

  @override
  bool operator ==(Object other) => other is TagDestination && other.tag == tag;

  @override
  int get hashCode => Object.hash(TagDestination, tag);
}

/// The vault's trash: what was deleted, to put back.
final class TrashDestination extends Destination {
  const TrashDestination();

  @override
  String get title => 'Trash';

  @override
  Map<String, Object?> toJson() => {'kind': 'trash'};

  @override
  bool operator ==(Object other) => other is TrashDestination;

  @override
  int get hashCode => (TrashDestination).hashCode;
}

/// A file or folder moved from [from] to [to].
final class PathMove {
  const PathMove(this.from, this.to);

  final VaultPath from, to;

  /// Where [path] ends up: [to] for [from] itself, the same place under [to] for a path inside
  /// the folder [from], null when the move doesn't touch it.
  VaultPath? destination(VaultPath path) {
    if (path == from) return to;
    if (from.isRoot || !path.isWithin(from)) return null;
    return to.child(path.key.substring(from.key.length + 1));
  }
}
