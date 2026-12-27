import 'dart:typed_data';

import 'esc_pos.dart';

export 'esc_pos.dart';

/// Web build: browsers cannot open Classic Bluetooth SPP sockets, so the
/// printer service is a safe no-op (receipt preview still works).
class BluetoothPrinterService {
  BluetoothPrinterService._();

  static final BluetoothPrinterService _instance = BluetoothPrinterService._();
  static BluetoothPrinterService get instance => _instance;

  static final Uint8List reset = EscPos.reset;
  static final Uint8List alignCenter = EscPos.alignCenter;
  static final Uint8List alignLeft = EscPos.alignLeft;
  static final Uint8List alignRight = EscPos.alignRight;
  static final Uint8List boldOn = EscPos.boldOn;
  static final Uint8List boldOff = EscPos.boldOff;
  static final Uint8List sizeNormal = EscPos.sizeNormal;
  static final Uint8List sizeLarge = EscPos.sizeLarge;

  bool get isSupported => false;
  bool get isConnected => false;

  Future<bool> adapterEnabled() async => false;
  Future<bool> requestEnable() async => false;

  Future<List<BtPrinterDevice>> bondedDevices() async => const [];

  Stream<BtPrinterDevice> get scanResults =>
      const Stream<BtPrinterDevice>.empty();

  void startScan() {}
  void stopScan() {}

  Future<bool> connect(String address) async => false;
  void disconnect() {}
  void print(Uint8List data) {}
  void printText(String text) {}
  void printNewLine() {}
}
