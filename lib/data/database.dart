import 'dart:typed_data';

/// CRUD contract of the local database (port of `com.refresh.pos.techicalservices.Database`).
///
/// Rows are plain maps keyed by column name, like Android's `ContentValues`.
abstract class Database {
  /// Runs a raw SELECT and returns every row as a column map.
  Future<List<Map<String, Object?>>> select(String query);

  /// Inserts [values] into [table] and returns the new row id.
  Future<int> insert(String table, Map<String, Object?> values);

  /// Updates the row whose `_id` is in [values]; returns whether a row changed.
  Future<bool> update(String table, Map<String, Object?> values);

  /// Deletes the row with the given `_id`; returns whether a row was removed.
  Future<bool> delete(String table, int id);

  /// Executes a raw SQL statement; returns whether it succeeded.
  Future<bool> execute(String query);

  /// Whether the underlying store can be exported as a file (false on web).
  bool get supportsFileBackup;

  /// Raw bytes of the database file, or null when unavailable.
  Future<Uint8List?> readFileBytes();

  /// Replaces the whole database with [bytes] (closes, overwrites, reopens).
  Future<bool> overwriteWithBytes(Uint8List bytes);
}

// Column value helpers. The original used ContentValues#getAsInteger /
// getAsDouble / getAsString, which coerce between numeric storage classes;
// these helpers do the same for the dynamic values sqflite returns.

int? asInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is bool) return value ? 1 : 0;
  return int.tryParse(value.toString());
}

double? asDouble(Object? value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is bool) return value ? 1.0 : 0.0;
  return double.tryParse(value.toString());
}

String? asString(Object? value) => value?.toString();

/// Normalises values coming from JSON sync messages so SQLite accepts them.
Object? normalizeDbValue(Object? value) {
  if (value is bool) return value ? 1 : 0;
  return value;
}
