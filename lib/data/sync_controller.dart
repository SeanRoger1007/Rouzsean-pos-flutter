import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../core/prefs.dart';
import 'database.dart';
import 'database_executor.dart';
import 'sync_transport.dart';

enum SyncMode { off, main, secondary }

/// Multi-device sync over LAN (port of `com.refresh.pos.domain.SyncController`).
///
/// * MAIN terminal: listens on TCP 8080, sends its database to every newly
///   connected client and relays write operations to all other clients.
/// * SECONDARY terminal: connects to the main terminal, applies every incoming
///   change locally and forwards its own writes to the main terminal.
class SyncController {
  static const int syncPort = 8080;

  static SyncController? _instance;
  static SyncController get instance =>
      _instance ??= SyncController._(createSyncTransport());

  static void init() {
    _instance ??= SyncController._(createSyncTransport());
  }

  SyncController._(this._transport) {
    _mode = _parseMode(AppPrefs.instance.syncMode);
    _serverIp = AppPrefs.instance.syncServerIp;
  }

  final SyncTransport _transport;
  DatabaseExecutor? _syncedDb;
  late SyncMode _mode;
  late String _serverIp;
  bool _isRunning = false;

  /// Database file access + UI refresh hooks, wired in by the app bootstrap.
  Future<Uint8List?> Function()? readDatabaseBytes;
  Future<bool> Function(Uint8List bytes)? overwriteDatabase;
  Future<void> Function()? onDatabaseReplaced;
  Future<void> Function()? onRemoteChange;

  bool get supported => _transport.supported;
  SyncMode get mode => _mode;
  String get serverIp => _serverIp;

  static SyncMode _parseMode(String raw) {
    switch (raw) {
      case 'MAIN':
        return SyncMode.main;
      case 'SECONDARY':
        return SyncMode.secondary;
      default:
        return SyncMode.off;
    }
  }

  String get _modeStorageName => _mode.name.toUpperCase();

  void setMode(SyncMode mode) {
    _mode = mode;
    AppPrefs.instance.syncMode = _modeStorageName;
  }

  void setServerIp(String ip) {
    _serverIp = ip;
    AppPrefs.instance.syncServerIp = ip;
  }

  void setDatabaseExecutor(DatabaseExecutor db) {
    _syncedDb = db;
  }

  void start() {
    if (_isRunning) return;
    _isRunning = true;
    if (_mode == SyncMode.main) {
      _startServer();
    } else if (_mode == SyncMode.secondary && _serverIp.isNotEmpty) {
      _startClientListener();
    }
  }

  /// Stops the current role and starts again with the (possibly new) settings.
  Future<void> restart() async {
    await _transport.stop();
    _isRunning = false;
    start();
  }

  void _startServer() {
    _transport.startServer(
      port: syncPort,
      onLine: (line) => unawaited(processIncomingMessage(line)),
      initialPayload: () async {
        final bytes = await readDatabaseBytes?.call();
        if (bytes == null || bytes.isEmpty) return null;
        return jsonEncode({'type': 'INITIAL_DB', 'data': base64Encode(bytes)});
      },
    );
  }

  void _startClientListener() {
    _transport.startClient(
      host: _serverIp,
      port: syncPort,
      onLine: (line) => unawaited(processIncomingMessage(line)),
      shouldRun: () => _isRunning && _mode == SyncMode.secondary,
    );
  }

  /// Sends a write operation to the main terminal / other clients.
  void sendMessage(String message) {
    if (_mode == SyncMode.secondary) {
      unawaited(
        _transport.sendToServer(
          host: _serverIp,
          port: syncPort,
          message: message,
        ),
      );
    } else if (_mode == SyncMode.main) {
      _transport.broadcast(message);
    }
  }

  Future<void> processIncomingMessage(String jsonStr) async {
    try {
      final json = jsonDecode(jsonStr) as Map<String, dynamic>;
      final type = json['type'] as String?;

      if (type == 'INITIAL_DB') {
        final bytes = base64Decode(json['data'] as String);
        final ok = await overwriteDatabase?.call(bytes) ?? false;
        if (ok) await onDatabaseReplaced?.call();
        return;
      }

      final db = _syncedDb;
      if (db == null) return;

      db.syncEnabled = false;
      try {
        switch (type) {
          case 'INSERT':
            await db.insert(
              json['table'] as String,
              _parseContentValues(json['data']),
            );
            break;
          case 'UPDATE':
            await db.update(
              json['table'] as String,
              _parseContentValues(json['data']),
            );
            break;
          case 'DELETE':
            await db.delete(json['table'] as String, asInt(json['id']) ?? -1);
            break;
          case 'EXECUTE':
            await db.execute(json['query'] as String);
            break;
        }
      } finally {
        db.syncEnabled = true;
      }
      await onRemoteChange?.call();
    } catch (_) {
      // malformed messages are ignored, as in the original
    }
  }

  Map<String, Object?> _parseContentValues(Object? raw) {
    final data = (raw as Map).cast<String, Object?>();
    return data.map((key, value) => MapEntry(key, normalizeDbValue(value)));
  }

  Future<String> getLocalIpAddress() => _transport.localIpAddress();
}
