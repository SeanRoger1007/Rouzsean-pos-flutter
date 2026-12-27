import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

Future<void> _prune(Directory dir, String prefix, int keep) async {
  final files = await dir
      .list()
      .where(
        (e) =>
            e is File &&
            p.basename(e.path).startsWith(prefix) &&
            e.path.endsWith('.db'),
      )
      .toList();
  files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
  for (var i = keep; i < files.length; i++) {
    try {
      await files[i].delete();
    } catch (_) {}
  }
}

/// Writes a daily automatic copy of the database next to it
/// (`<db folder>/backups/auto/POS_auto_<date>.db`) unless today's copy already
/// exists, keeping only the newest [keep] copies. Returns the new file path,
/// or null when nothing was written.
Future<String?> writeAutoBackup({
  required String dbPath,
  required Uint8List bytes,
  required String dateStr,
  int keep = 7,
}) async {
  try {
    if (bytes.isEmpty) return null;
    final dir = Directory(p.join(p.dirname(dbPath), 'backups', 'auto'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'POS_auto_$dateStr.db'));
    if (await file.exists()) return null;
    await file.writeAsBytes(bytes, flush: true);
    await _prune(dir, 'POS_auto_', keep);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Saves a copy of the database as it was right before a restore
/// (`<db folder>/backups/POS_before_restore_<timestamp>.db`), keeping only the
/// newest [keep] copies. Returns the new file path, or null on failure.
Future<String?> writeRestoreSafetyCopy({
  required String dbPath,
  required Uint8List bytes,
  required String timestamp,
  int keep = 5,
}) async {
  try {
    if (bytes.isEmpty) return null;
    final dir = Directory(p.join(p.dirname(dbPath), 'backups'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'POS_before_restore_$timestamp.db'));
    await file.writeAsBytes(bytes, flush: true);
    await _prune(dir, 'POS_before_restore_', keep);
    return file.path;
  } catch (_) {
    return null;
  }
}
