import 'dart:io';

final Set<String> _ensuredDirs = <String>{};

Future<String?> readMockStore(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsString();
}

Future<void> writeMockStore(String path, String contents) async {
  final file = File(path);
  if (_ensuredDirs.add(path)) {
    await file.parent.create(recursive: true);
  }
  await file.writeAsString(contents);
}
