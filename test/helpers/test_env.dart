import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/core/prefs.dart';
import 'package:rouzsean_pos/data/dao/capital_dao.dart';
import 'package:rouzsean_pos/data/dao/customer_dao.dart';
import 'package:rouzsean_pos/data/dao/inventory_dao.dart';
import 'package:rouzsean_pos/data/dao/loading_dao.dart';
import 'package:rouzsean_pos/data/dao/sale_dao.dart';
import 'package:rouzsean_pos/data/dao/shift_dao.dart';
import 'package:rouzsean_pos/data/dao/staff_dao.dart';
import 'package:rouzsean_pos/data/database_executor.dart';
import 'package:rouzsean_pos/data/sqlite_database.dart';
import 'package:rouzsean_pos/data/sync_controller.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/finance/finance_controller.dart';
import 'package:rouzsean_pos/domain/inventory/inventory.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/inventory/stock_adjustment_controller.dart';
import 'package:rouzsean_pos/domain/loading/loading_controller.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale_ledger.dart';
import 'package:rouzsean_pos/domain/sale/sale_return_controller.dart';
import 'package:rouzsean_pos/domain/shift/shift_controller.dart';
import 'package:rouzsean_pos/domain/staff/staff_controller.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// Boots the data layer against a throwaway SQLite file, mirroring
/// `AppBootstrap.init` without path_provider / sync networking.
class TestEnv {
  TestEnv._(this.dir, this.raw, this.db);

  final Directory dir;
  final SqliteDatabase raw;
  final DatabaseExecutor db;
  final AppState appState = AppState();

  static int _counter = 0;

  /// [noIsolate] runs SQLite on the calling isolate, which lets database calls
  /// complete inside the fake-async zone of `testWidgets`.
  static Future<TestEnv> create({
    Map<String, Object> prefs = const {},
    bool noIsolate = false,
  }) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ffi.sqfliteFfiInit();
    sqf.databaseFactory = noIsolate
        ? ffi.databaseFactoryFfiNoIsolate
        : ffi.databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(prefs);
    await AppPrefs.load();
    SyncController.init();
    DateTimeStrategy.setCustomFormat(DateTimeStrategy.sqlDateTimePattern);

    final dir = Directory.systemTemp.createTempSync(
      'rouzsean_pos_test_${_counter++}_',
    );
    final raw = await SqliteDatabase.open(p.join(dir.path, 'POS.db'));
    final db = DatabaseExecutor(raw);

    Inventory.setInventoryDao(InventoryDaoImpl(db));
    StockAdjustmentController.init(InventoryDaoImpl(db));
    Register.setSaleDao(SaleDaoImpl(db));
    SaleLedger.setSaleDao(SaleDaoImpl(db));
    SaleReturnController.init(SaleDaoImpl(db));
    LoadingController.setLoadingDao(LoadingDaoImpl(db));
    StaffController.init(StaffDaoImpl(db));
    ShiftController.init(ShiftDaoImpl(db));
    CapitalController.init(CapitalDaoImpl(db));
    FinanceController.init(db);
    CustomerController.init(CustomerDaoImpl(db));

    return TestEnv._(dir, raw, db);
  }

  Future<void> dispose() async {
    await raw.close();
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }

  Inventory get inventory => Inventory.instance;

  Future<Product> addProduct(
    String name, {
    double price = 10,
    double stock = 0,
    double cost = 0,
    bool isPack = false,
    int piecesPerPack = 1,
    double piecePrice = 0,
    int categoryId = -1,
    int lowStockThreshold = 10,
  }) async {
    final catalog = inventory.productCatalog;
    final id = await catalog.addProduct(
      Product(
        Product.undefinedId,
        name,
        'BC-$name',
        price,
        lowStockThreshold: lowStockThreshold,
        categoryId: categoryId,
        isPack: isPack,
        piecesPerPack: piecesPerPack,
        piecePrice: piecePrice,
      ),
    );
    final product = (await catalog.getProductById(id))!;
    if (stock > 0) {
      await inventory.stock.addProductLot(
        DateTimeStrategy.getCurrentTime(),
        stock,
        product,
        cost,
      );
    }
    return product;
  }
}
