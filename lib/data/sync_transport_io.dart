import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// TCP transport for the multi-device sync feature (dart:io platforms only).
/// Speaks the same newline-delimited JSON protocol as the original
/// SyncController (port 8080).
class SyncTransport {
  ServerSocket? _server;
  final List<Socket> _clients = [];
  Socket? _clientSocket;
  bool _stopped = false;

  bool get supported => true;

  Future<bool> startServer({
    required int port,
    required void Function(String line) onLine,
    required Future<String?> Function() initialPayload,
  }) async {
    try {
      _stopped = false;
      final server = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        port,
        shared: true,
      );
      _server = server;
      server.listen((socket) => _handleClient(socket, onLine, initialPayload));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _handleClient(
    Socket socket,
    void Function(String line) onLine,
    Future<String?> Function() initialPayload,
  ) async {
    _clients.add(socket);
    _listenLines(socket, (line) {
      onLine(line);
      broadcast(line, except: socket);
    });
    try {
      // Send the full database to the newly connected client.
      final initial = await initialPayload();
      if (initial != null) socket.writeln(initial);
    } catch (_) {
      _clients.remove(socket);
      socket.destroy();
    }
  }

  void _listenLines(Socket socket, void Function(String line) onLine) {
    String buffer = '';
    socket.listen(
      (data) {
        buffer += utf8.decode(data, allowMalformed: true);
        int idx;
        while ((idx = buffer.indexOf('\n')) >= 0) {
          final line = buffer.substring(0, idx).trimRight();
          buffer = buffer.substring(idx + 1);
          if (line.isNotEmpty) onLine(line);
        }
      },
      onDone: () {
        _clients.remove(socket);
        if (identical(socket, _clientSocket)) _clientSocket = null;
      },
      onError: (_) {
        _clients.remove(socket);
        if (identical(socket, _clientSocket)) _clientSocket = null;
      },
      cancelOnError: true,
    );
  }

  void broadcast(String message, {Socket? except}) {
    for (final socket in List<Socket>.of(_clients)) {
      if (identical(socket, except)) continue;
      try {
        socket.writeln(message);
      } catch (_) {
        _clients.remove(socket);
      }
    }
  }

  Future<void> startClient({
    required String host,
    required int port,
    required void Function(String line) onLine,
    required bool Function() shouldRun,
  }) async {
    _stopped = false;
    // Retry loop: reconnect every 5 seconds while sync is in secondary mode.
    unawaited(() async {
      while (shouldRun() && !_stopped) {
        try {
          final socket = await Socket.connect(
            host,
            port,
            timeout: const Duration(seconds: 5),
          );
          _clientSocket = socket;
          _listenLines(socket, onLine);
          await socket.done.catchError((_) {});
        } catch (_) {
          await Future<void>.delayed(const Duration(seconds: 5));
        }
      }
    }());
  }

  Future<void> sendToServer({
    required String host,
    required int port,
    required String message,
  }) async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 5),
      );
      socket.writeln(message);
      await socket.flush();
      socket.destroy();
    } catch (_) {
      // server unreachable: drop the message like the original
    }
  }

  Future<String> localIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final intf in interfaces) {
        final name = intf.name.toLowerCase();
        if (name.contains('wlan') ||
            name.contains('eth') ||
            name.contains('wi-fi') ||
            name.contains('en')) {
          for (final addr in intf.addresses) {
            if (!addr.isLoopback && !addr.address.contains(':')) {
              return addr.address;
            }
          }
        }
      }
      for (final intf in interfaces) {
        for (final addr in intf.addresses) {
          if (!addr.isLoopback && !addr.address.contains(':')) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return 'Unknown (Check Wi-Fi)';
  }

  Future<void> stop() async {
    _stopped = true;
    _clientSocket?.destroy();
    _clientSocket = null;
    for (final socket in List<Socket>.of(_clients)) {
      socket.destroy();
    }
    _clients.clear();
    await _server?.close();
    _server = null;
  }
}

SyncTransport createSyncTransport() => SyncTransport();
