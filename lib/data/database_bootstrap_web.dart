import 'dart:typed_data';

import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web storage bootstrap: SQLite compiled to WebAssembly, persisted in IndexedDB.
/// There is no database file on the web, so file backup/sync-catch-up are unavailable.
class DatabaseBootstrap {
  DatabaseBootstrap._();

  static bool get isWeb => true;
  static bool get supportsFileBackup => false;

  static Future<String> prepare() async {
    sqf.databaseFactory = databaseFactoryFfiWeb;
    return 'POS.db';
  }

  static Future<Uint8List?> readDbFile(String path) async => null;

  static Future<bool> writeDbFile(String path, Uint8List bytes) async => false;
}
