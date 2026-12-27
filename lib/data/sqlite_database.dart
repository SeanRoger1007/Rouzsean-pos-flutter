import 'dart:typed_data';

import 'package:sqflite/sqflite.dart' as sqf;

import '../core/date_time_strategy.dart';
import '../domain/backup_files.dart';
import 'database.dart';
import 'database_bootstrap.dart';
import 'database_contents.dart';

/// SQLite implementation of [Database] (port of `AndroidDatabase`).
/// Owns the schema (version 29), seeds and the upgrade/repair script.
class SqliteDatabase implements Database {
  SqliteDatabase._(this.path, this._db);

  final String path;
  sqf.Database _db;

  static Future<SqliteDatabase> open(String path) async {
    final db = await _openRaw(path);
    return SqliteDatabase._(path, db);
  }

  static Future<sqf.Database> _openRaw(String path) {
    return sqf.openDatabase(
      path,
      options: sqf.OpenDatabaseOptions(
        version: DatabaseContents.databaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  static Future<void> _onCreate(sqf.Database db, int version) async {
    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableProductCatalog}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'barcode TEXT,'
      'unit_price DOUBLE,'
      'image_path TEXT,'
      'low_stock_threshold INTEGER DEFAULT 10,'
      'category_id INTEGER DEFAULT -1,'
      'is_pack INTEGER DEFAULT 0,'
      'pieces_per_pack INTEGER DEFAULT 1,'
      'piece_price DOUBLE DEFAULT 0.0,'
      'status TEXT DEFAULT \'ACTIVE\''
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableStock}('
      '_id INTEGER PRIMARY KEY,'
      'product_id INTEGER,'
      'quantity DOUBLE,'
      'cost DOUBLE,'
      'date_added TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableStockSum}('
      '_id INTEGER PRIMARY KEY,'
      'quantity DOUBLE'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableSale}('
      '_id INTEGER PRIMARY KEY,'
      'start_time TEXT,'
      'end_time TEXT,'
      'status TEXT,'
      'payment TEXT,'
      'total DOUBLE,'
      'orders INTEGER,'
      'seller_name TEXT DEFAULT \'Owner\','
      'discount DOUBLE DEFAULT 0,'
      'paid_total DOUBLE,'
      'voided INTEGER DEFAULT 0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableSaleLineItem}('
      '_id INTEGER PRIMARY KEY,'
      'sale_id INTEGER,'
      'product_id INTEGER,'
      'quantity DOUBLE,'
      'unit_price DOUBLE,'
      'is_piece_sale INTEGER DEFAULT 0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableStaff}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'role TEXT,'
      'daily_salary DOUBLE,'
      'default_hours DOUBLE DEFAULT 12.0,'
      'pos_role TEXT DEFAULT \'CASHIER\','
      'pin_hash TEXT DEFAULT \'\''
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableStaffWorkLog}('
      '_id INTEGER PRIMARY KEY,'
      'staff_id INTEGER,'
      'date TEXT,'
      'hours_worked DOUBLE DEFAULT 8.0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableCategory}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'color TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableFinanceCategory}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'type TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableFinanceTransaction}('
      '_id INTEGER PRIMARY KEY,'
      'category_id INTEGER,'
      'amount DOUBLE,'
      'date TEXT,'
      'account TEXT,'
      'notes TEXT,'
      'type TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableCapital}('
      'key TEXT PRIMARY KEY,'
      'value DOUBLE DEFAULT 0.0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableLoadingCategory}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'balance DOUBLE DEFAULT 0.0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableLoadingSubCategory}('
      '_id INTEGER PRIMARY KEY,'
      'cat_id INTEGER,'
      'name TEXT,'
      'cost DOUBLE,'
      'price DOUBLE'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableLoadingTransaction}('
      '_id INTEGER PRIMARY KEY,'
      'cat_id INTEGER,'
      'subcat_id INTEGER,'
      'type TEXT,'
      'amount_deducted DOUBLE,'
      'amount_sold DOUBLE,'
      'amount_paid DOUBLE,'
      'date TEXT,'
      'payment_method TEXT DEFAULT \'CASH\''
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableCustomer}('
      '_id INTEGER PRIMARY KEY,'
      'name TEXT,'
      'phone TEXT,'
      'created_at TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableCustomerLedger}('
      '_id INTEGER PRIMARY KEY,'
      'customer_id INTEGER,'
      'sale_id INTEGER DEFAULT -1,'
      'type TEXT,'
      'amount DOUBLE,'
      'account TEXT DEFAULT \'\','
      'note TEXT,'
      'date TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableSaleReturn}('
      '_id INTEGER PRIMARY KEY,'
      'sale_id INTEGER,'
      'type TEXT,'
      'amount DOUBLE,'
      'account TEXT DEFAULT \'\','
      'reason TEXT DEFAULT \'\','
      'date TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableSaleReturnItem}('
      '_id INTEGER PRIMARY KEY,'
      'return_id INTEGER,'
      'sale_id INTEGER,'
      'line_item_id INTEGER DEFAULT -1,'
      'product_id INTEGER,'
      'quantity DOUBLE,'
      'amount DOUBLE DEFAULT 0,'
      'is_piece_sale INTEGER DEFAULT 0'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableStockAdjustment}('
      '_id INTEGER PRIMARY KEY,'
      'product_id INTEGER,'
      'type TEXT,'
      'quantity DOUBLE,'
      'unit_cost DOUBLE DEFAULT 0,'
      'total_cost DOUBLE DEFAULT 0,'
      'reason TEXT,'
      'note TEXT DEFAULT \'\','
      'date TEXT'
      ');',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.tableShift}('
      '_id INTEGER PRIMARY KEY,'
      'status TEXT DEFAULT \'OPEN\','
      'opened_at TEXT,'
      'opened_by TEXT,'
      'opening_cash DOUBLE DEFAULT 0,'
      'register_at_open DOUBLE DEFAULT 0,'
      'gcash_at_open DOUBLE DEFAULT 0,'
      'closed_at TEXT,'
      'closed_by TEXT DEFAULT \'\','
      'counted_cash DOUBLE,'
      'expected_cash DOUBLE,'
      'variance DOUBLE,'
      'gcash_end DOUBLE,'
      'total_sales DOUBLE DEFAULT 0,'
      'notes TEXT DEFAULT \'\','
      'report_json TEXT DEFAULT \'\''
      ');',
    );

    // Seed initial data safely
    await _seedDefaultFinanceCategories(db);
    await _seedDefaultLoadingCategories(db);

    // Default capital keys
    await db.execute(
      'INSERT OR IGNORE INTO ${DatabaseContents.tableCapital} (key, value) VALUES (\'store_cash\', 0.0);',
    );
    await db.execute(
      'INSERT OR IGNORE INTO ${DatabaseContents.tableCapital} (key, value) VALUES (\'gcash_balance\', 0.0);',
    );

    await db.execute(
      'CREATE TABLE ${DatabaseContents.language}('
      '_id INTEGER PRIMARY KEY,'
      'language TEXT'
      ');',
    );
  }

  static Future<void> _seedDefaultLoadingCategories(sqf.Database db) async {
    const cats = ['Globe', 'Smart'];
    for (final name in cats) {
      await db.execute(
        'INSERT INTO ${DatabaseContents.tableLoadingCategory} (name, balance) '
        'SELECT \'$name\', 0.0 WHERE NOT EXISTS (SELECT 1 FROM ${DatabaseContents.tableLoadingCategory} WHERE name = \'$name\');',
      );
    }
  }

  static Future<void> _seedDefaultFinanceCategories(sqf.Database db) async {
    const expenses = [
      'Batelec',
      'Water Utility',
      'Online Shopping',
      'Inventory',
      'OWNER_USE',
    ];
    for (final name in expenses) {
      await db.execute(
        'INSERT INTO ${DatabaseContents.tableFinanceCategory} (name, type) '
        'SELECT \'$name\', \'EXPENSE\' WHERE NOT EXISTS (SELECT 1 FROM ${DatabaseContents.tableFinanceCategory} WHERE name = \'$name\' AND type = \'EXPENSE\');',
      );
    }
    await db.execute(
      'INSERT INTO ${DatabaseContents.tableFinanceCategory} (name, type) '
      'SELECT \'Other Income\', \'INCOME\' WHERE NOT EXISTS (SELECT 1 FROM ${DatabaseContents.tableFinanceCategory} WHERE name = \'Other Income\' AND type = \'INCOME\');',
    );
  }

  static Future<void> _onUpgrade(
    sqf.Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 26) {
      // Comprehensive Schema Repair and Cleanup (carried over from AndroidDatabase)
      try {
        // 1. Ensure all tables exist
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableStaff} (_id INTEGER PRIMARY KEY, name TEXT, role TEXT, daily_salary DOUBLE, default_hours DOUBLE DEFAULT 12.0);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableStaffWorkLog} (_id INTEGER PRIMARY KEY, staff_id INTEGER, date TEXT, hours_worked DOUBLE DEFAULT 8.0);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableFinanceCategory} (_id INTEGER PRIMARY KEY, name TEXT, type TEXT);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableFinanceTransaction} (_id INTEGER PRIMARY KEY, category_id INTEGER, amount DOUBLE, date TEXT, account TEXT, notes TEXT, type TEXT);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableCategory} (_id INTEGER PRIMARY KEY, name TEXT, color TEXT);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableCapital} (key TEXT PRIMARY KEY, value DOUBLE DEFAULT 0.0);',
        );

        // Loading Station Tables
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableLoadingCategory} (_id INTEGER PRIMARY KEY, name TEXT, balance DOUBLE DEFAULT 0.0);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableLoadingSubCategory} (_id INTEGER PRIMARY KEY, cat_id INTEGER, name TEXT, cost DOUBLE, price DOUBLE);',
        );
        await db.execute(
          'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableLoadingTransaction} (_id INTEGER PRIMARY KEY, cat_id INTEGER, subcat_id INTEGER, type TEXT, amount_deducted DOUBLE, amount_sold DOUBLE, amount_paid DOUBLE, date TEXT, payment_method TEXT DEFAULT \'CASH\');',
        );

        // 2. Add all missing columns to existing tables
        final repairs = [
          'ALTER TABLE ${DatabaseContents.tableProductCatalog} ADD COLUMN is_pack INTEGER DEFAULT 0;',
          'ALTER TABLE ${DatabaseContents.tableProductCatalog} ADD COLUMN pieces_per_pack INTEGER DEFAULT 1;',
          'ALTER TABLE ${DatabaseContents.tableProductCatalog} ADD COLUMN piece_price DOUBLE DEFAULT 0.0;',
          'ALTER TABLE ${DatabaseContents.tableProductCatalog} ADD COLUMN status TEXT DEFAULT \'ACTIVE\';',
          'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN seller_name TEXT DEFAULT \'Owner\';',
          'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN payment TEXT DEFAULT \'n/a\';',
          'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN payment_method TEXT DEFAULT \'n/a\';',
          'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN total DOUBLE DEFAULT 0.0;',
          'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN orders INTEGER DEFAULT 0;',
          'ALTER TABLE ${DatabaseContents.tableSaleLineItem} ADD COLUMN is_piece_sale INTEGER DEFAULT 0;',
          'ALTER TABLE ${DatabaseContents.tableStaff} ADD COLUMN default_hours DOUBLE DEFAULT 12.0;',
          'ALTER TABLE ${DatabaseContents.tableStaffWorkLog} ADD COLUMN hours_worked DOUBLE DEFAULT 8.0;',
          'ALTER TABLE ${DatabaseContents.tableFinanceTransaction} ADD COLUMN account TEXT DEFAULT \'CASH\';',
          'ALTER TABLE ${DatabaseContents.tableFinanceTransaction} ADD COLUMN type TEXT DEFAULT \'EXPENSE\';',
          'ALTER TABLE ${DatabaseContents.tableLoadingTransaction} ADD COLUMN payment_method TEXT DEFAULT \'CASH\';',
          'DROP TABLE IF EXISTS product_variation;',
        ];

        for (final sql in repairs) {
          try {
            await db.execute(sql);
          } catch (_) {}
        }

        // 3. One-time deduplication of Finance Categories
        await db.execute(
          'DELETE FROM ${DatabaseContents.tableFinanceCategory} WHERE _id NOT IN (SELECT MIN(_id) FROM ${DatabaseContents.tableFinanceCategory} GROUP BY name, type);',
        );

        // 4. Ensure default categories exist safely
        await _seedDefaultFinanceCategories(db);
        await _seedDefaultLoadingCategories(db);

        // 5. Ensure default capital keys exist
        await db.execute(
          'INSERT OR IGNORE INTO ${DatabaseContents.tableCapital} (key, value) VALUES (\'store_cash\', 0.0);',
        );
        await db.execute(
          'INSERT OR IGNORE INTO ${DatabaseContents.tableCapital} (key, value) VALUES (\'gcash_balance\', 0.0);',
        );
      } catch (_) {
        // keep the original's best-effort behaviour
      }
    }

    if (oldVersion < 27) {
      // Customer utang (credit) ledger.
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableCustomer} (_id INTEGER PRIMARY KEY, name TEXT, phone TEXT, created_at TEXT);',
      );
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableCustomerLedger} (_id INTEGER PRIMARY KEY, customer_id INTEGER, sale_id INTEGER DEFAULT -1, type TEXT, amount DOUBLE, account TEXT DEFAULT \'\', note TEXT, date TEXT);',
      );
    }

    if (oldVersion < 28) {
      // Void & refund support: discount / amount charged / voided flag on the
      // sale, plus the return records.
      const columns = [
        'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN discount DOUBLE DEFAULT 0;',
        'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN paid_total DOUBLE;',
        'ALTER TABLE ${DatabaseContents.tableSale} ADD COLUMN voided INTEGER DEFAULT 0;',
      ];
      for (final sql in columns) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableSaleReturn} (_id INTEGER PRIMARY KEY, sale_id INTEGER, type TEXT, amount DOUBLE, account TEXT DEFAULT \'\', reason TEXT DEFAULT \'\', date TEXT);',
      );
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableSaleReturnItem} (_id INTEGER PRIMARY KEY, return_id INTEGER, sale_id INTEGER, line_item_id INTEGER DEFAULT -1, product_id INTEGER, quantity DOUBLE, amount DOUBLE DEFAULT 0, is_piece_sale INTEGER DEFAULT 0);',
      );
    }

    if (oldVersion < 29) {
      // Stock adjustments (write-offs and stock-in corrections).
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableStockAdjustment} (_id INTEGER PRIMARY KEY, product_id INTEGER, type TEXT, quantity DOUBLE, unit_cost DOUBLE DEFAULT 0, total_cost DOUBLE DEFAULT 0, reason TEXT, note TEXT DEFAULT \'\', date TEXT);',
      );
    }

    if (oldVersion < 30) {
      // Staff PIN roles and shifts (X / Z readings).
      const staffColumns = [
        'ALTER TABLE ${DatabaseContents.tableStaff} ADD COLUMN pos_role TEXT DEFAULT \'CASHIER\';',
        'ALTER TABLE ${DatabaseContents.tableStaff} ADD COLUMN pin_hash TEXT DEFAULT \'\';',
      ];
      for (final sql in staffColumns) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${DatabaseContents.tableShift} (_id INTEGER PRIMARY KEY, status TEXT DEFAULT \'OPEN\', opened_at TEXT, opened_by TEXT, opening_cash DOUBLE DEFAULT 0, register_at_open DOUBLE DEFAULT 0, gcash_at_open DOUBLE DEFAULT 0, closed_at TEXT, closed_by TEXT DEFAULT \'\', counted_cash DOUBLE, expected_cash DOUBLE, variance DOUBLE, gcash_end DOUBLE, total_sales DOUBLE DEFAULT 0, notes TEXT DEFAULT \'\', report_json TEXT DEFAULT \'\');',
      );
    }
  }

  @override
  Future<bool> execute(String query) async {
    try {
      await _db.execute(query);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Map<String, Object?>>> select(String query) async {
    return _db.rawQuery(query);
  }

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    return _db.insert(table, values);
  }

  @override
  Future<bool> update(String table, Map<String, Object?> values) async {
    final row = await _db.update(
      table,
      values,
      where: '_id = ?',
      whereArgs: ['${values['_id']}'],
    );
    return row > 0;
  }

  @override
  Future<bool> delete(String table, int id) async {
    final row = await _db.delete(table, where: '_id = ?', whereArgs: ['$id']);
    return row > 0;
  }

  @override
  bool get supportsFileBackup => DatabaseBootstrap.supportsFileBackup;

  @override
  Future<Uint8List?> readFileBytes() => DatabaseBootstrap.readDbFile(path);

  /// Path of the safety copy written before the last restore, if any.
  String? lastSafetyCopyPath;

  @override
  Future<bool> overwriteWithBytes(Uint8List bytes) async {
    if (!DatabaseBootstrap.supportsFileBackup) return false;
    // Keep a copy of the current data so a wrong restore can be undone.
    final previous = await DatabaseBootstrap.readDbFile(path);
    if (previous != null && previous.isNotEmpty) {
      lastSafetyCopyPath = await writeRestoreSafetyCopy(
        dbPath: path,
        bytes: previous,
        timestamp: DateTimeStrategy.formatDate(
          DateTimeStrategy.now(),
          'yyyyMMdd_HHmmss',
        ),
      );
    }
    try {
      await _db.close();
    } catch (_) {}
    final ok = await DatabaseBootstrap.writeDbFile(path, bytes);
    _db = await _openRaw(path);
    return ok;
  }

  Future<void> close() async {
    try {
      await _db.close();
    } catch (_) {}
  }
}
