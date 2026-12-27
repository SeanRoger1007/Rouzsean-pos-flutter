import '../core/prefs.dart';

/// Inventory settings persisted in SharedPreferences (port of `InventorySettingsController`).
class InventorySettingsController {
  InventorySettingsController._();

  static final InventorySettingsController _instance =
      InventorySettingsController._();
  static InventorySettingsController get instance => _instance;

  static const int defaultThreshold = 10;

  int getLowStockThreshold() => AppPrefs.instance.lowStockThreshold;

  void setLowStockThreshold(int threshold) {
    AppPrefs.instance.lowStockThreshold = threshold;
  }
}
