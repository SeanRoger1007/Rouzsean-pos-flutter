import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Export / restore of the SQLite database file (port of `BackupController`,
/// using the platform document pickers instead of Android's SAF intents).
class BackupController {
  BackupController._();

  /// Opens a save dialog and writes [bytes] to the chosen location.
  /// Returns true on success, false on failure, null when the user cancelled.
  static Future<bool?> exportDatabase(Uint8List bytes, String fileName) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/octet-stream',
        dialogTitle: 'Save backup',
      );
      return uri != null;
    } catch (_) {
      return false;
    }
  }

  /// Opens a file picker and returns the bytes of the chosen backup file,
  /// or null when cancelled / unreadable.
  static Future<Uint8List?> pickBackupFile() async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Select backup file',
        type: FileType.any,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }
}
