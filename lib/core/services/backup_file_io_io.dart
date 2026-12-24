import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Saves [content] as a UTF-8 JSON file using the platform save dialog.
///
/// Returns `true` if the user saved the file, or `false` if canceled.
Future<bool> saveBackupJsonFile({
  required String fileName,
  required String content,
}) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  final savedUri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    mimeType: 'application/json',
    dialogTitle: 'Save Backup',
    darwinOptions: const DarwinOptions(saveExtensions: ['json']),
    windowsOptions: const WindowsOptions(saveExtensions: ['json']),
    linuxOptions: const LinuxOptions(saveExtensions: ['json']),
  );
  return savedUri != null;
}

/// Opens a file picker filtered to `.json` files and returns the UTF-8 contents.
///
/// Returns `null` if the user canceled the picker.
Future<String?> pickBackupJsonFile() async {
  final picked = await FilePicker.pickFile(
    dialogTitle: 'Select Backup JSON',
    type: FileType.custom,
    allowedExtensions: const ['json'],
  );
  if (picked == null) return null;

  try {
    final bytes = await picked.readAsBytes();
    if (bytes.isNotEmpty) {
      return utf8.decode(bytes);
    }
  } catch (_) {
    final path = picked.path;
    if (path != null && path.isNotEmpty) {
      return File(path).readAsString();
    }
    rethrow;
  }

  final path = picked.path;
  if (path != null && path.isNotEmpty) {
    return File(path).readAsString();
  }
  return '';
}
