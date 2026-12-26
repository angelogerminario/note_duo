import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'file_dialogs.dart';
import 'pasteboard.dart';

/// Images picked for a note (the toolbar's image button, the slash menu's Image): the photo library
/// on iOS, several at once, in the order picked; an open panel for images on the Mac
/// (`file_picker`, internal 383). A photo taken with the camera where there is one (the toolbar's
/// camera, the slash menu's Take photo: the system's camera screen through `image_picker`, internal
/// 1162). Widget tests override it.
final photoPickerProvider = Provider<PhotoPicker>((ref) => const LibraryPhotoPicker());

abstract interface class PhotoPicker {
  /// The picked images, each with its own name; empty when cancelled.
  Future<List<PastedFile>> pick();

  /// Whether this device can take a photo (phones and tablets; computers can't).
  bool get hasCamera;

  /// A photo taken with the camera, named `Photo 20261211153000.jpg`; empty when cancelled or
  /// when the camera can't be used (no camera, access refused).
  Future<List<PastedFile>> takePhoto();
}

final class LibraryPhotoPicker implements PhotoPicker {
  const LibraryPhotoPicker();

  @override
  bool get hasCamera => ImagePicker().supportsImageSource(ImageSource.camera);

  @override
  Future<List<PastedFile>> takePhoto() async {
    final XFile? photo;
    try {
      // Without its metadata: no photo library access asked for a photo taken here. A JPEG at
      // 90: the camera's full size, a third of the bytes of 100 in a vault that syncs.
      photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        requestFullMetadata: false,
      );
    } on PlatformException {
      return const []; // no camera (a simulator), or the camera refused
    }
    if (photo == null) return const [];
    final dot = photo.name.lastIndexOf('.');
    return [
      PastedFile(
        bytes: await photo.readAsBytes(),
        name: 'Photo ${PastedFile.stamp(DateTime.now())}',
        extension: dot < 0 ? 'jpg' : photo.name.substring(dot + 1).toLowerCase(),
        isImage: true,
      ),
    ];
  }

  @override
  Future<List<PastedFile>> pick() async {
    final files = await fileDialog(
      () => FilePicker.pickFiles(
        type: FileType.image,
        dialogTitle: 'Insert Pictures',
        // A photo in a format any device shows (an iPhone's HEIC becomes a JPEG): Obsidian on a
        // computer can't show HEIC.
        darwinOptions: const DarwinOptions(assetRepresentationMode: DarwinAssetRepresentationMode.compatible),
      ),
    );
    return [
      for (final f in files)
        PastedFile(
          bytes: await f.readAsBytes(),
          name: f.name,
          extension: (f.extension ?? 'jpg').toLowerCase(),
          isImage: true,
        ),
    ];
  }
}
