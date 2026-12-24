import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Saves [content] as a UTF-8 JSON download in the browser via Blob save.
///
/// Returns `true` if the save completed, or `false` if canceled.
Future<bool> saveBackupJsonFile({
  required String fileName,
  required String content,
}) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  final savedUri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    mimeType: 'application/json',
  );
  return savedUri != null;
}

/// Opens a browser file picker filtered to `.json` files and returns UTF-8 text.
///
/// Returns `null` if the user canceled the picker.
Future<String?> pickBackupJsonFile() async {
  final picked = await FilePicker.pickFile(
    dialogTitle: 'Select Backup JSON',
    type: FileType.custom,
    allowedExtensions: const ['json'],
  );
  if (picked == null) return null;

  final bytes = await picked.readAsBytes();
  return utf8.decode(bytes);
}
