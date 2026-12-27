import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Contents of a backup file: the database bytes plus the app settings that
/// were bundled with them (null for a plain `POS.db` backup).
class BackupContents {
  BackupContents(this.dbBytes, this.settings);

  final Uint8List dbBytes;
  final Map<String, Object?>? settings;
}

/// Packs the database and the transferable app settings into one backup file
/// (a small zip), and reads both the bundled format and plain `POS.db` files
/// (older backups and backups from the original Android app).
class BackupBundle {
  BackupBundle._();

  static const String dbEntry = 'POS.db';
  static const String settingsEntry = 'settings.json';

  static const List<int> _zipMagic = [0x50, 0x4B, 0x03, 0x04];
  static const List<int> _sqliteMagic = [
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66, //
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static bool isZip(List<int> bytes) => _startsWith(bytes, _zipMagic);
  static bool isSqlite(List<int> bytes) => _startsWith(bytes, _sqliteMagic);

  static Uint8List buildZip({
    required List<int> dbBytes,
    required Map<String, Object?> settings,
  }) {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes(dbEntry, dbBytes))
      ..addFile(
        ArchiveFile.bytes(settingsEntry, utf8.encode(jsonEncode(settings))),
      );
    return ZipEncoder().encodeBytes(archive);
  }

  /// Reads a backup file. Returns null when [bytes] is neither a bundled
  /// backup nor a SQLite database file.
  static BackupContents? parse(List<int> bytes) {
    if (isSqlite(bytes)) {
      return BackupContents(Uint8List.fromList(bytes), null);
    }
    if (!isZip(bytes)) return null;
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      Uint8List? db;
      Map<String, Object?>? settings;
      for (final file in archive) {
        if (!file.isFile) continue;
        if (file.name == dbEntry) {
          db = file.readBytes();
        } else if (file.name == settingsEntry) {
          final raw = file.readBytes();
          if (raw != null) {
            final decoded = jsonDecode(utf8.decode(raw));
            if (decoded is Map) {
              settings = decoded.map(
                (key, value) => MapEntry(key.toString(), value),
              );
            }
          }
        }
      }
      if (db == null || db.isEmpty) return null;
      return BackupContents(db, settings);
    } catch (_) {
      return null;
    }
  }
}
