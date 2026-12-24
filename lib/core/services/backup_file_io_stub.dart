/// Fallback stub for unsupported platforms.
Future<bool> saveBackupJsonFile({
  required String fileName,
  required String content,
}) {
  throw UnsupportedError('Backup file saving is not supported on this platform.');
}

/// Fallback stub for unsupported platforms.
Future<String?> pickBackupJsonFile() {
  throw UnsupportedError('Backup file picking is not supported on this platform.');
}
