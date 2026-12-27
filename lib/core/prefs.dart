import 'package:shared_preferences/shared_preferences.dart';

/// Thin typed wrapper over SharedPreferences.
///
/// The original app used six separate preference files ("ThemeSettings",
/// "InventorySettings", "ReceiptPrefs", "PrinterPrefs", "Settings",
/// "StaffPrefs", "SyncPrefs"); their names are used as key prefixes here so
/// the keys stay distinct inside the single Flutter preference store.
class AppPrefs {
  AppPrefs._(this._sp);

  static AppPrefs? _instance;
  static bool get isLoaded => _instance != null;
  static AppPrefs get instance => _instance!;

  final SharedPreferences _sp;

  static Future<AppPrefs> load() async {
    _instance = AppPrefs._(await SharedPreferences.getInstance());
    return _instance!;
  }

  // ---- ThemeSettings ----
  static const int themeLight = 0;
  static const int themeDark = 1;

  int get theme => _sp.getInt('ThemeSettings.current_theme') ?? themeLight;
  set theme(int value) => _sp.setInt('ThemeSettings.current_theme', value);

  // ---- InventorySettings ----
  int get lowStockThreshold =>
      _sp.getInt('InventorySettings.low_stock_threshold') ?? 10;
  set lowStockThreshold(int value) =>
      _sp.setInt('InventorySettings.low_stock_threshold', value);

  // ---- ReceiptPrefs ----
  String get receiptAddress =>
      _sp.getString('ReceiptPrefs.address') ?? 'Pob 4 Calatagan Batangas';
  set receiptAddress(String value) =>
      _sp.setString('ReceiptPrefs.address', value);

  String get receiptPhone =>
      _sp.getString('ReceiptPrefs.phone') ?? '09270727160';
  set receiptPhone(String value) => _sp.setString('ReceiptPrefs.phone', value);

  bool get receiptHidePhone => _sp.getBool('ReceiptPrefs.hide_phone') ?? false;
  set receiptHidePhone(bool value) =>
      _sp.setBool('ReceiptPrefs.hide_phone', value);

  // ---- Settings ----
  String get dateFormat =>
      _sp.getString('Settings.date_format') ?? 'yyyy-MM-dd HH:mm:ss';
  set dateFormat(String value) => _sp.setString('Settings.date_format', value);

  // ---- StaffPrefs ----
  String get lastStaffPromptDate =>
      _sp.getString('StaffPrefs.last_prompt_date') ?? '';
  set lastStaffPromptDate(String value) =>
      _sp.setString('StaffPrefs.last_prompt_date', value);

  // ---- PrinterPrefs ----
  String? get printerAddress => _sp.getString('PrinterPrefs.address');
  String? get printerName => _sp.getString('PrinterPrefs.name');

  Future<void> savePrinter(String address, String name) async {
    await _sp.setString('PrinterPrefs.address', address);
    await _sp.setString('PrinterPrefs.name', name);
  }

  Future<void> forgetPrinter() async {
    await _sp.remove('PrinterPrefs.address');
    await _sp.remove('PrinterPrefs.name');
  }

  /// Paper width for system-printed receipts: '58' or '80' (mm).
  String get printerPaperSize =>
      _sp.getString('PrinterPrefs.paper_size') ?? '58';
  set printerPaperSize(String value) =>
      _sp.setString('PrinterPrefs.paper_size', value);

  // ---- PinPrefs (owner PIN; device-only, never exported in backups) ----
  String get ownerPinHash => _sp.getString('PinPrefs.owner_pin_hash') ?? '';
  set ownerPinHash(String value) =>
      _sp.setString('PinPrefs.owner_pin_hash', value);

  // ---- SyncPrefs ----
  String get syncMode => _sp.getString('SyncPrefs.mode') ?? 'OFF';
  set syncMode(String value) => _sp.setString('SyncPrefs.mode', value);

  String get syncServerIp => _sp.getString('SyncPrefs.server_ip') ?? '';
  set syncServerIp(String value) => _sp.setString('SyncPrefs.server_ip', value);

  // ---- Backup ----

  /// Settings that travel with a backup to a new device. Device-specific
  /// prefs (saved printer, sync role/IP, staff prompt) are left out.
  Map<String, Object?> exportTransferableSettings() => {
    'theme': theme,
    'low_stock_threshold': lowStockThreshold,
    'receipt_address': receiptAddress,
    'receipt_phone': receiptPhone,
    'receipt_hide_phone': receiptHidePhone,
    'date_format': dateFormat,
  };

  /// Applies settings read from a backup. Unknown or malformed values are
  /// ignored so a hand-edited file cannot break the app.
  Future<void> applyTransferableSettings(Map<String, Object?> values) async {
    final themeValue = values['theme'];
    if (themeValue is num &&
        (themeValue.toInt() == themeLight || themeValue.toInt() == themeDark)) {
      await _sp.setInt('ThemeSettings.current_theme', themeValue.toInt());
    }
    final threshold = values['low_stock_threshold'];
    if (threshold is num && threshold >= 0) {
      await _sp.setInt(
        'InventorySettings.low_stock_threshold',
        threshold.toInt(),
      );
    }
    final address = values['receipt_address'];
    if (address is String) {
      await _sp.setString('ReceiptPrefs.address', address);
    }
    final phone = values['receipt_phone'];
    if (phone is String) {
      await _sp.setString('ReceiptPrefs.phone', phone);
    }
    final hidePhone = values['receipt_hide_phone'];
    if (hidePhone is bool) {
      await _sp.setBool('ReceiptPrefs.hide_phone', hidePhone);
    }
    final dateFormat = values['date_format'];
    if (dateFormat is String && dateFormat.isNotEmpty) {
      await _sp.setString('Settings.date_format', dateFormat);
    }
  }
}
