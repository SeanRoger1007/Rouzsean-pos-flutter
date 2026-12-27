import 'dart:async';

import '../data/dao/capital_dao.dart';
import '../data/dao/customer_dao.dart';
import '../data/dao/inventory_dao.dart';
import '../data/dao/loading_dao.dart';
import '../data/dao/sale_dao.dart';
import '../data/dao/shift_dao.dart';
import '../data/dao/staff_dao.dart';
import '../data/database_bootstrap.dart';
import '../data/database_executor.dart';
import '../data/sqlite_database.dart';
import '../data/sync_controller.dart';
import '../domain/backup_files.dart';
import '../domain/capital/capital_controller.dart';
import '../domain/finance/finance_controller.dart';
import '../domain/inventory/inventory.dart';
import '../domain/inventory/stock_adjustment_controller.dart';
import '../domain/loading/loading_controller.dart';
import '../domain/sale/register.dart';
import '../domain/sale/sale_ledger.dart';
import '../domain/sale/sale_return_controller.dart';
import '../domain/shift/shift_controller.dart';
import '../domain/staff/staff_controller.dart';
import '../domain/utang/customer_controller.dart';
import 'app_state.dart';
import 'date_time_strategy.dart';
import 'prefs.dart';

/// Opens the database, injects every DAO and starts multi-device sync.
/// This is the Flutter counterpart of `SplashScreenActivity.initiateCoreApp()`.
class AppBootstrap {
  AppBootstrap._();

  static late SqliteDatabase rawDatabase;
  static late DatabaseExecutor database;
  static late AppState appState;

  static Future<void> init(AppState state) async {
    appState = state;

    await AppPrefs.load();

    final path = await DatabaseBootstrap.prepare();
    rawDatabase = await SqliteDatabase.open(path);
    database = DatabaseExecutor(rawDatabase);

    final sync = SyncController.instance;
    database.setSyncController(sync);
    sync.setDatabaseExecutor(database);

    final inventoryDao = InventoryDaoImpl(database);
    final saleDao = SaleDaoImpl(database);
    final staffDao = StaffDaoImpl(database);
    final capitalDao = CapitalDaoImpl(database);
    final loadingDao = LoadingDaoImpl(database);
    final customerDao = CustomerDaoImpl(database);

    Inventory.setInventoryDao(inventoryDao);
    StockAdjustmentController.init(inventoryDao);
    Register.setSaleDao(saleDao);
    SaleLedger.setSaleDao(saleDao);
    SaleReturnController.init(saleDao);
    LoadingController.setLoadingDao(loadingDao);

    StaffController.init(staffDao);
    ShiftController.init(ShiftDaoImpl(database));
    CapitalController.init(capitalDao);
    FinanceController.init(database);
    CustomerController.init(customerDao);

    DateTimeStrategy.setCustomFormat(AppPrefs.instance.dateFormat);

    // Multi-device sync hooks
    sync.readDatabaseBytes = () => rawDatabase.readFileBytes();
    sync.overwriteDatabase = (bytes) => rawDatabase.overwriteWithBytes(bytes);
    sync.onDatabaseReplaced = () async => state.refreshAll();
    sync.onRemoteChange = () async => state.refreshAll();
    sync.start();

    // Daily safety copy of the database (kept for 7 days; no-op on web).
    unawaited(_autoBackup(path));
  }

  static Future<void> _autoBackup(String path) async {
    try {
      final bytes = await DatabaseBootstrap.readDbFile(path);
      if (bytes == null || bytes.isEmpty) return;
      await writeAutoBackup(
        dbPath: path,
        bytes: bytes,
        dateStr: DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
      );
    } catch (_) {}
  }
}
