import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// Native (Android / Windows / Linux / macOS) storage bootstrap.
class DatabaseBootstrap {
  DatabaseBootstrap._();

  static bool get isWeb => false;
  static bool get supportsFileBackup => true;

  /// Selects the sqflite factory for this platform and returns the DB path.
  static Future<String> prepare() async {
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      return p.join(await sqf.getDatabasesPath(), 'POS.db');
    }
    // Desktop (Windows / Linux): use the FFI SQLite implementation.
    ffi.sqfliteFfiInit();
    sqf.databaseFactory = ffi.databaseFactoryFfi;
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return p.join(dir.path, 'POS.db');
  }

  static Future<Uint8List?> readDbFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  static Future<bool> writeDbFile(String path, Uint8List bytes) async {
    try {
      await File(path).writeAsBytes(bytes, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
