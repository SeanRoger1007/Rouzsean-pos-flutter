import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_classic/flutter_blue_classic.dart';
import 'package:gbk_codec/gbk_codec.dart';

import 'esc_pos.dart';

export 'esc_pos.dart';

/// Classic Bluetooth (SPP) ESC/POS printer client.
///
/// Port of `BluetoothPrinterService`. Uses `flutter_blue_classic`, which is
/// Android-only (Bluetooth Classic SPP is not available on Windows/Linux/web
/// or for non-MFi devices on iOS); on other platforms every call degrades to
/// "not supported" so the rest of the app keeps working.
class BluetoothPrinterService {
  BluetoothPrinterService._();

  static final BluetoothPrinterService _instance = BluetoothPrinterService._();
  static BluetoothPrinterService get instance => _instance;

  // ESC/POS commands (kept as statics to mirror the original Java API)
  static final Uint8List reset = EscPos.reset;
  static final Uint8List alignCenter = EscPos.alignCenter;
  static final Uint8List alignLeft = EscPos.alignLeft;
  static final Uint8List alignRight = EscPos.alignRight;
  static final Uint8List boldOn = EscPos.boldOn;
  static final Uint8List boldOff = EscPos.boldOff;
  static final Uint8List sizeNormal = EscPos.sizeNormal;
  static final Uint8List sizeLarge = EscPos.sizeLarge;

  FlutterBlueClassic? _classic;
  BluetoothConnection? _connection;
  StreamSubscription<BluetoothDevice>? _scanSubscription;
  final StreamController<BtPrinterDevice> _scanController =
      StreamController<BtPrinterDevice>.broadcast();

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  FlutterBlueClassic get _blue =>
      _classic ??= FlutterBlueClassic(usesFineLocation: true);

  bool get isConnected => _connection?.isConnected ?? false;

  Future<bool> adapterEnabled() async {
    if (!isSupported) return false;
    try {
      return await _blue.isEnabled;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestEnable() async {
    if (!isSupported) return false;
    try {
      return await _blue.turnOn();
    } catch (_) {
      return false;
    }
  }

  static String _nameOf(BluetoothDevice d) {
    final name = (d.name ?? '').trim();
    if (name.isNotEmpty) return name;
    final alias = (d.alias ?? '').trim();
    if (alias.isNotEmpty) return alias;
    return d.address;
  }

  Future<List<BtPrinterDevice>> bondedDevices() async {
    if (!isSupported) return const [];
    try {
      final devices = await _blue.bondedDevices ?? const <BluetoothDevice>[];
      return devices
          .map((d) => BtPrinterDevice(_nameOf(d), d.address))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Stream of devices found while discovery is running.
  Stream<BtPrinterDevice> get scanResults => _scanController.stream;

  void startScan() {
    if (!isSupported) return;
    _scanSubscription ??= _blue.scanResults.listen((device) {
      _scanController.add(BtPrinterDevice(_nameOf(device), device.address));
    });
    try {
      _blue.startScan();
    } catch (_) {}
  }

  void stopScan() {
    try {
      _blue.stopScan();
    } catch (_) {}
  }

  Future<bool> connect(String address) async {
    if (!isSupported || address.isEmpty) return false;
    disconnect();
    try {
      final connection = await _blue.connect(address);
      if (connection == null) return false;
      _connection = connection;
      return connection.isConnected;
    } catch (_) {
      disconnect();
      return false;
    }
  }

  void disconnect() {
    try {
      _connection?.dispose();
    } catch (_) {}
    _connection = null;
  }

  void print(Uint8List data) {
    final connection = _connection;
    if (connection != null && connection.isConnected) {
      try {
        connection.output.add(data);
      } catch (_) {
        disconnect();
      }
    }
  }

  /// Text is sent as GBK, like the original (most thermal printers expect it
  /// for special characters / currency symbols).
  void printText(String text) {
    print(Uint8List.fromList(gbk.encode(text)));
  }

  void printNewLine() => printText('\n');
}
