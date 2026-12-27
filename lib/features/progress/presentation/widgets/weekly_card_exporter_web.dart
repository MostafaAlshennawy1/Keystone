import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Triggers a browser PNG Blob download for the rendered weekly focus card.
///
/// Returns `true` if the download anchor was triggered, `false` otherwise.
Future<bool> exportWeeklyCardPng(Uint8List pngBytes, String filename) async {
  try {
    final blob = web.Blob(
      <web.BlobPart>[pngBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = filename
      ..style.display = 'none';
    final body = web.document.body;
    if (body == null) {
      web.URL.revokeObjectURL(url);
      return false;
    }
    body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return true;
  } catch (_) {
    return false;
  }
}
