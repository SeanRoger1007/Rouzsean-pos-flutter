import 'dart:convert';
import 'dart:typed_data';

import 'database.dart';
import 'sync_controller.dart';

/// Synchronised wrapper around a [Database] (port of `DatabaseExecutor`).
/// Intercepts every successful write and broadcasts it through [SyncController].
class DatabaseExecutor implements Database {
  DatabaseExecutor(this._database);

  final Database _database;
  SyncController? _syncController;
  bool syncEnabled = true;

  void setSyncController(SyncController sync) {
    _syncController = sync;
  }

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    final id = await _database.insert(table, values);
    final sync = _syncController;
    if (id != -1 && sync != null && syncEnabled) {
      _broadcastChange(sync, 'INSERT', table, values);
    }
    return id;
  }

  @override
  Future<bool> update(String table, Map<String, Object?> values) async {
    final success = await _database.update(table, values);
    final sync = _syncController;
    if (success && sync != null && syncEnabled) {
      _broadcastChange(sync, 'UPDATE', table, values);
    }
    return success;
  }

  @override
  Future<bool> delete(String table, int id) async {
    final success = await _database.delete(table, id);
    final sync = _syncController;
    if (success && sync != null && syncEnabled) {
      sync.sendMessage(
        jsonEncode({'type': 'DELETE', 'table': table, 'id': id}),
      );
    }
    return success;
  }

  @override
  Future<bool> execute(String query) async {
    final success = await _database.execute(query);
    final sync = _syncController;
    if (success && sync != null && syncEnabled) {
      sync.sendMessage(jsonEncode({'type': 'EXECUTE', 'query': query}));
    }
    return success;
  }

  @override
  Future<List<Map<String, Object?>>> select(String query) =>
      _database.select(query);

  @override
  bool get supportsFileBackup => _database.supportsFileBackup;

  @override
  Future<Uint8List?> readFileBytes() => _database.readFileBytes();

  @override
  Future<bool> overwriteWithBytes(Uint8List bytes) =>
      _database.overwriteWithBytes(bytes);

  void _broadcastChange(
    SyncController sync,
    String type,
    String table,
    Map<String, Object?> values,
  ) {
    try {
      sync.sendMessage(
        jsonEncode({
          'type': type,
          'table': table,
          'data': values.map(
            (key, value) => MapEntry(key, normalizeDbValue(value)),
          ),
        }),
      );
    } catch (_) {
      // unserialisable values are skipped, like the original
    }
  }
}
