/// Multi-device sync uses raw TCP sockets, which are unavailable in browsers.
/// The web build keeps the feature visible but inactive.
class SyncTransport {
  bool get supported => false;
  Future<bool> startServer({
    required int port,
    required void Function(String line) onLine,
    required Future<String?> Function() initialPayload,
  }) async => false;
  void broadcast(String message) {}
  Future<void> startClient({
    required String host,
    required int port,
    required void Function(String line) onLine,
    required bool Function() shouldRun,
  }) async {}
  Future<void> sendToServer({
    required String host,
    required int port,
    required String message,
  }) async {}
  Future<String> localIpAddress() async => 'Unknown (Check Wi-Fi)';
  Future<void> stop() async {}
}

SyncTransport createSyncTransport() => SyncTransport();
