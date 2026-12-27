import 'dart:typed_data';

/// ESC/POS control sequences used by the thermal printer (same bytes as the
/// constants on the original `BluetoothPrinterService`).
abstract final class EscPos {
  static final Uint8List reset = Uint8List.fromList(const [0x1B, 0x40]);
  static final Uint8List alignCenter = Uint8List.fromList(const [
    0x1B,
    0x61,
    0x01,
  ]);
  static final Uint8List alignLeft = Uint8List.fromList(const [
    0x1B,
    0x61,
    0x00,
  ]);
  static final Uint8List alignRight = Uint8List.fromList(const [
    0x1B,
    0x61,
    0x02,
  ]);
  static final Uint8List boldOn = Uint8List.fromList(const [0x1B, 0x45, 0x01]);
  static final Uint8List boldOff = Uint8List.fromList(const [0x1B, 0x45, 0x00]);
  static final Uint8List sizeNormal = Uint8List.fromList(const [
    0x1D,
    0x21,
    0x00,
  ]);
  static final Uint8List sizeLarge = Uint8List.fromList(const [
    0x1D,
    0x21,
    0x11,
  ]);
}

/// A Bluetooth device as shown on the Printers screen.
class BtPrinterDevice {
  const BtPrinterDevice(this.name, this.address);

  final String name;
  final String address;
}
