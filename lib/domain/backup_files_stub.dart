import 'dart:typed_data';

/// Web stub: there is no database file to copy in the browser build.
Future<String?> writeAutoBackup({
  required String dbPath,
  required Uint8List bytes,
  required String dateStr,
  int keep = 7,
}) async => null;

Future<String?> writeRestoreSafetyCopy({
  required String dbPath,
  required Uint8List bytes,
  required String timestamp,
  int keep = 5,
}) async => null;
