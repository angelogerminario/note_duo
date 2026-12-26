import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';
import '../workspace/workspace.dart';
import 'pdf_document.dart';
import 'pdf_engine.dart';
import 'pdf_passwords.dart';

/// PDFium couldn't open the PDF.
final class PdfCantOpen implements Exception {
  const PdfCantOpen(this.problem, {this.tried = false});
  final PdfProblem problem;

  /// A password was tried.
  final bool tried;

  @override
  String toString() => switch (problem) {
    PdfProblem.password => 'This PDF is locked with a password.',
    PdfProblem.damaged => 'This PDF is damaged or isn’t a PDF.',
  };
}

/// The open PDF at a path: one [PdfDocument] shared by every tab showing it (the Duo's two
/// sides), kept while one does; saved as it closes. Null while no vault is open; an error
/// when the file can't be read ([PdfCantOpen], the vault's).
final pdfDocumentProvider = FutureProvider.autoDispose.family<PdfDocument?, VaultPath>((ref, path) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final engine = ref.watch(pdfEngineProvider);
  final password = ref.watch(pdfPasswordsProvider.select((p) => p[path]));
  if (session == null || engine == null) return null;
  final opened = await engine.open(path, password: password);
  if (opened is PdfProblem) throw PdfCantOpen(opened, tried: password != null);
  final source = opened as PdfSource;
  if (!ref.mounted) {
    unawaited(source.close());
    return null;
  }
  final document = PdfDocument(vault: session.vault, path: path, source: source, readOnly: session.readOnly);
  final removeDocument = session.addDocument(document);
  keepUntilSaved(ref, document, (path) => 'the ink in “${path.stem}”');
  ref.onDispose(() {
    removeDocument();
    session.keepOpenFor(document.close());
    document.dispose();
  });
  keepWhileInATab(ref, path);
  return document;
}, retry: (_, _) => null);
