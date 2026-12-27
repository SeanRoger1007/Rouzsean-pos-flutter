import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart' as sqf;

import '../data/database_contents.dart';
import 'backup_bundle.dart';

/// Tables that every Rouzsean POS database (v26 and newer) has. A file
/// without them is a random SQLite database, not a backup of the app.
const List<String> _requiredTables = [
  DatabaseContents.tableProductCatalog,
  DatabaseContents.tableStock,
  DatabaseContents.tableStockSum,
  DatabaseContents.tableSale,
  DatabaseContents.tableSaleLineItem,
  DatabaseContents.tableCategory,
  DatabaseContents.tableFinanceCategory,
  DatabaseContents.tableFinanceTransaction,
  DatabaseContents.tableCapital,
  DatabaseContents.tableStaff,
  DatabaseContents.tableStaffWorkLog,
  DatabaseContents.tableLoadingCategory,
  DatabaseContents.tableLoadingTransaction,
];

/// Checks that [bytes] are an intact Rouzsean POS SQLite database written by
/// this or an older app version. Returns null when it is safe to restore, or
/// a message explaining why it cannot be restored.
Future<String?> validateBackupBytes(Uint8List bytes) async {
  const notBackup = 'That file is not a Rouzsean POS backup.';
  if (!BackupBundle.isSqlite(bytes)) return notBackup;
  Directory? dir;
  sqf.Database? db;
  try {
    dir = Directory.systemTemp.createTempSync('rouzsean_backup_check_');
    final path = '${dir.path}${Platform.pathSeparator}backup.db';
    await File(path).writeAsBytes(bytes, flush: true);
    db = await sqf.openDatabase(
      path,
      options: sqf.OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    final versionRows = await db.rawQuery('PRAGMA user_version');
    final version = versionRows.isEmpty
        ? 0
        : (versionRows.first.values.first as num?)?.toInt() ?? 0;
    if (version > DatabaseContents.databaseVersion) {
      return 'This backup was made by a newer version of the app. Update the app, then try again.';
    }
    final tableRows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = tableRows
        .map((row) => row['name']?.toString() ?? '')
        .toSet();
    if (!_requiredTables.every(tables.contains)) return notBackup;
    final checkRows = await db.rawQuery('PRAGMA quick_check');
    final intact =
        checkRows.isNotEmpty &&
        checkRows.first.values.first?.toString().toLowerCase() == 'ok';
    if (!intact) return 'This backup file is damaged and cannot be restored.';
    return null;
  } catch (_) {
    return notBackup;
  } finally {
    try {
      await db?.close();
    } catch (_) {}
    try {
      dir?.deleteSync(recursive: true);
    } catch (_) {}
  }
}
