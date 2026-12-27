import 'dart:typed_data';

/// Safe non-web fallback returning `false` when PNG Blob download is unavailable.
Future<bool> exportWeeklyCardPng(Uint8List pngBytes, String filename) async {
  return false;
}
