/// Canvas pages (CANVAS.md): a `.canvas` file's open document (`canvasDocumentProvider`, one
/// per canvas, shared by the tabs showing it) and its board (`CanvasView`). Layer 1.
library;

export 'canvas_history_buttons.dart';
export 'canvas_view.dart';
export 'document/canvas_document.dart' show CanvasDocument;
export 'document/canvas_document_provider.dart';
export 'embed/canvas_embed.dart' show CanvasEmbed, canvasEmbedBody;
