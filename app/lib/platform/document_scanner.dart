import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Paper scanned with the camera into a PDF, a page each: the system's own scanner on iPhone and
/// iPad (VisionKit) and Android (ML Kit), through `cunning_document_scanner`. Computers have none.
/// Widget tests override it.
final documentScannerProvider = Provider<DocumentScanner>((ref) => const PackageDocumentScanner());

abstract interface class DocumentScanner {
  /// Whether this device can scan.
  bool get available;

  /// The scan, a PDF; null when cancelled. Throws [ScanFailed].
  Future<Uint8List?> scan();
}

final class ScanFailed implements Exception {
  const ScanFailed(this.message);

  /// For the user.
  final String message;
}

final class PackageDocumentScanner implements DocumentScanner {
  const PackageDocumentScanner();

  @override
  bool get available =>
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<Uint8List?> scan() async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(output: ScanOutput.pdf);
      final pdf = result?.pdf;
      if (pdf == null) return null;
      final path = pdf.startsWith('file:') ? Uri.parse(pdf).toFilePath() : pdf;
      try {
        return await File(path).readAsBytes();
      } finally {
        // No copy of the paper left outside the vault.
        await CunningDocumentScanner.cleanCache();
      }
    } on CunningDocumentScannerException catch (e) {
      throw ScanFailed(_words(e.code));
    } on PlatformException catch (e) {
      throw ScanFailed(_words(e.code));
    } on FileSystemException {
      throw ScanFailed(_words(null));
    }
  }

  static String _words(String? code) => switch (code) {
    'permission_denied' => 'Note Duo can’t use the camera. Allow it in the device’s settings.',
    'UNAVAILABLE' => 'This device has no document camera.',
    _ => 'The document couldn’t be scanned. Try again.',
  };
}
