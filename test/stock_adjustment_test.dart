import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/data/database_contents.dart';
import 'package:rouzsean_pos/data/sqlite_database.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/finance/finance_controller.dart';
import 'package:rouzsean_pos/domain/inventory/stock_adjustment.dart';
import 'package:rouzsean_pos/domain/inventory/stock_adjustment_controller.dart';
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await TestEnv.create();
  });

  tearDown(() async {
    await env.dispose();
  });

  String todayStr() =>
      DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now());

  test('writing off stock lowers stock and records the average cost without moving cash', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
    final capital = CapitalController.instance;
    await capital.setStoreCash(100);
    await capital.setGcashBalance(250);
    final controller = StockAdjustmentController.instance;

    expect(await controller.averageCost(coke.id), closeTo(15, 0.0001));
    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: 2,
        reason: StockAdjustment.reasonDamaged,
        note: '  box torn  ',
      ),
      isNull,
    );

    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 8);
    expect(await capital.getStoreCash(), 100);
    expect(await capital.getGcashBalance(), 250);
    // Write-offs are not finance transactions, so nothing is double counted.
    expect(
      await FinanceController.instance.getTransactionsBetween(
        'EXPENSE',
        todayStr(),
        todayStr(),
      ),
      isEmpty,
    );

    final stored = await controller.getAllAdjustments();
    expect(stored.length, 1);
    final a = stored.single;
    expect(a.productId, coke.id);
    expect(a.isRemoval, isTrue);
    expect(a.isAddition, isFalse);
    expect(a.type, StockAdjustment.typeRemove);
    expect(a.quantity, 2);
    expect(a.unitCost, closeTo(15, 0.0001));
    expect(a.totalCost, closeTo(30, 0.0001));
    expect(a.reason, StockAdjustment.reasonDamaged);
    expect(a.note, 'box torn');
    expect(a.date, startsWith(todayStr()));
  });

  test(
    'write-offs are valued at the weighted average cost of all lots',
    () async {
      final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      await env.inventory.stock.addProductLot(
        DateTimeStrategy.getCurrentTime(),
        10,
        coke,
        18,
      );
      final controller = StockAdjustmentController.instance;

      // 10 x ₱15 + 10 x ₱18 = ₱330 for 20 units -> ₱16.50 each.
      expect(await controller.averageCost(coke.id), closeTo(16.5, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 20);

      expect(
        await controller.adjust(
          productId: coke.id,
          type: StockAdjustment.typeRemove,
          quantity: 4,
          reason: StockAdjustment.reasonExpired,
        ),
        isNull,
      );
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 16);
      final a = (await controller.getAllAdjustments()).single;
      expect(a.unitCost, closeTo(16.5, 0.0001));
      expect(a.totalCost, closeTo(66, 0.0001));
    },
  );

  test('adjustments reject bad quantities, unknown products and removing more than is on hand', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 17, cost: 15);
    final controller = StockAdjustmentController.instance;

    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: 0,
        reason: StockAdjustment.reasonDamaged,
      ),
      'Quantity must be greater than zero',
    );
    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: -2,
        reason: StockAdjustment.reasonDamaged,
      ),
      'Quantity must be greater than zero',
    );
    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeAdd,
        quantity: double.nan,
        reason: StockAdjustment.reasonFound,
      ),
      'Quantity must be greater than zero',
    );
    expect(
      await controller.adjust(
        productId: 9999,
        type: StockAdjustment.typeRemove,
        quantity: 1,
        reason: StockAdjustment.reasonDamaged,
      ),
      'Product not found',
    );
    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: 18,
        reason: StockAdjustment.reasonLost,
      ),
      'Not enough stock: only 17 on hand',
    );

    // Rejected attempts leave no record and do not touch stock.
    expect(await controller.getAllAdjustments(), isEmpty);
    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 17);

    // Removing exactly what is on hand is allowed and empties the stock.
    expect(
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: 17,
        reason: StockAdjustment.reasonLost,
      ),
      isNull,
    );
    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 0);
    expect(
      (await controller.getAllAdjustments()).single.totalCost,
      closeTo(255, 0.0001),
    );
  });

  test(
    'adding stock back raises stock at average cost without touching expenses',
    () async {
      final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      final controller = StockAdjustmentController.instance;

      expect(
        await controller.adjust(
          productId: coke.id,
          type: StockAdjustment.typeAdd,
          quantity: 5,
          reason: StockAdjustment.reasonFound,
          note: 'miscounted',
        ),
        isNull,
      );
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 15);

      final a = (await controller.getAllAdjustments()).single;
      expect(a.isAddition, isTrue);
      expect(a.isRemoval, isFalse);
      expect(a.type, StockAdjustment.typeAdd);
      expect(a.unitCost, closeTo(15, 0.0001));
      expect(a.totalCost, closeTo(75, 0.0001));
      expect(a.reason, StockAdjustment.reasonFound);
      expect(a.note, 'miscounted');
      expect(a.date, startsWith(todayStr()));
      expect(
        await FinanceController.instance.getTransactionsBetween(
          'EXPENSE',
          todayStr(),
          todayStr(),
        ),
        isEmpty,
      );
    },
  );

  test('pack products adjust in pieces and stock without a purchase cost is valued at zero', () async {
    final piattos = await env.addProduct(
      'Piattos',
      price: 12,
      stock: 2,
      cost: 45,
      isPack: true,
      piecesPerPack: 6,
      piecePrice: 12,
    );
    final controller = StockAdjustmentController.instance;
    expect(await controller.averageCost(piattos.id), closeTo(45, 0.0001));

    // Add one piece (1/6 of a pack): worth ₱45 / 6 = ₱7.50.
    expect(
      await controller.adjust(
        productId: piattos.id,
        type: StockAdjustment.typeAdd,
        quantity: 1 / 6,
        reason: StockAdjustment.reasonFound,
      ),
      isNull,
    );
    expect(
      await env.inventory.stock.getStockSumDoubleById(piattos.id),
      closeTo(2 + 1 / 6, 0.000001),
    );
    var a = (await controller.getAllAdjustments()).first;
    expect(a.totalCost, closeTo(7.5, 0.0001));

    // Remove half a pack (3 pieces): worth ₱22.50.
    expect(
      await controller.adjust(
        productId: piattos.id,
        type: StockAdjustment.typeRemove,
        quantity: 0.5,
        reason: StockAdjustment.reasonDamaged,
      ),
      isNull,
    );
    expect(
      await env.inventory.stock.getStockSumDoubleById(piattos.id),
      closeTo(2 + 1 / 6 - 0.5, 0.000001),
    );
    a = (await controller.getAllAdjustments()).first;
    expect(a.totalCost, closeTo(22.5, 0.0001));

    // 1 pack 4 pieces are left on hand: removing more is rejected.
    expect(
      await controller.adjust(
        productId: piattos.id,
        type: StockAdjustment.typeRemove,
        quantity: 101 / 6,
        reason: StockAdjustment.reasonDamaged,
      ),
      'Not enough stock: only 1 pk 4 pc on hand',
    );

    // Stock labels for pack products and plain products.
    expect(
      StockAdjustmentController.quantityLabel(piattos, 1 + 1 / 6),
      '1 pk 1 pc',
    );
    expect(StockAdjustmentController.quantityLabel(piattos, 1), '1 pk');
    expect(StockAdjustmentController.quantityLabel(piattos, 1 / 6), '1 pc');
    expect(StockAdjustmentController.quantityLabel(piattos, 0), '0 pc');

    // A product with no purchase lot has no cost: write-offs are ₱0.
    final yakult = await env.addProduct('Yakult', price: 12, stock: 3);
    expect(StockAdjustmentController.quantityLabel(yakult, 3), '3');
    expect(await controller.averageCost(yakult.id), 0);
    expect(
      await controller.adjust(
        productId: yakult.id,
        type: StockAdjustment.typeRemove,
        quantity: 1,
        reason: StockAdjustment.reasonOther,
      ),
      isNull,
    );
    a = (await controller.getAllAdjustments()).first;
    expect(a.totalCost, 0);
    expect(await env.inventory.stock.getStockSumDoubleById(yakult.id), 2);
  });

  test('reason labels and per-direction reason lists', () {
    expect(StockAdjustment.removeReasons, [
      StockAdjustment.reasonDamaged,
      StockAdjustment.reasonExpired,
      StockAdjustment.reasonLost,
      StockAdjustment.reasonCorrection,
      StockAdjustment.reasonOther,
    ]);
    expect(StockAdjustment.addReasons, [
      StockAdjustment.reasonFound,
      StockAdjustment.reasonCorrection,
      StockAdjustment.reasonOther,
    ]);
    expect(StockAdjustment.reasonLabel('DAMAGED'), 'Damaged');
    expect(StockAdjustment.reasonLabel('EXPIRED'), 'Expired');
    expect(StockAdjustment.reasonLabel('LOST'), 'Lost / Missing');
    expect(StockAdjustment.reasonLabel('FOUND'), 'Found stock');
    expect(StockAdjustment.reasonLabel('CORRECTION'), 'Correction');
    expect(StockAdjustment.reasonLabel('OTHER'), 'Other');
    expect(StockAdjustment.reasonLabel('SOMETHING'), 'Other');
  });

  test(
    'adjustments are listed newest first and can be filtered by date',
    () async {
      final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      final controller = StockAdjustmentController.instance;
      await controller.adjust(
        productId: coke.id,
        type: StockAdjustment.typeRemove,
        quantity: 1,
        reason: StockAdjustment.reasonExpired,
      );
      await env.db.insert(DatabaseContents.tableStockAdjustment, {
        'product_id': coke.id,
        'type': 'REMOVE',
        'quantity': 2.0,
        'unit_cost': 15.0,
        'total_cost': 30.0,
        'reason': 'DAMAGED',
        'note': '',
        'date': '2020-01-15 10:30:00',
      });

      final all = await controller.getAllAdjustments();
      expect(all.length, 2);
      expect(all.first.date, startsWith(todayStr()));
      expect(all.last.date, '2020-01-15 10:30:00');

      final today = DateTimeStrategy.now();
      final todayOnly = await controller.getAdjustmentsDuring(today, today);
      expect(todayOnly.length, 1);
      expect(todayOnly.single.totalCost, closeTo(15, 0.0001));

      final old = DateTime(2020, 1, 15);
      final oldOnly = await controller.getAdjustmentsDuring(old, old);
      expect(oldOnly.single.totalCost, 30);

      expect(
        await controller.getAdjustmentsDuring(
          DateTime(2021, 6, 1),
          DateTime(2021, 6, 30),
        ),
        isEmpty,
      );
    },
  );

  test('databases from schema version 28 gain the stock_adjustment table on upgrade', () async {
    ffi.sqfliteFfiInit();
    sqf.databaseFactory = ffi.databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('rouzsean_pos_upgrade29_');
    final path = p.join(dir.path, 'POS.db');
    try {
      // Simulate a POS.db written by the previous version (schema 28).
      final old = await sqf.openDatabase(
        path,
        options: sqf.OpenDatabaseOptions(
          version: 28,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE sale (_id INTEGER PRIMARY KEY, start_time TEXT, end_time TEXT, status TEXT, payment TEXT, total DOUBLE, orders INTEGER, seller_name TEXT DEFAULT \'Owner\', discount DOUBLE DEFAULT 0, paid_total DOUBLE, voided INTEGER DEFAULT 0);',
            );
            await db.execute(
              "INSERT INTO sale (start_time, end_time, status, payment, total, orders) VALUES ('2026-01-05 09:00:00', '2026-01-05 09:05:00', 'ENDED', 'CASH', 40.0, 2);",
            );
          },
        ),
      );
      await old.close();

      final upgraded = await SqliteDatabase.open(path);
      final tables = await upgraded.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'stock_adjustment'",
      );
      expect(tables.length, 1);

      await upgraded.execute(
        "INSERT INTO stock_adjustment (product_id, type, quantity, unit_cost, total_cost, reason, note, date) VALUES (1, 'REMOVE', 2.0, 15.0, 30.0, 'DAMAGED', '', '2026-01-05 10:00:00')",
      );
      final saved = await upgraded.select('SELECT * FROM stock_adjustment');
      expect(saved.single['type'], 'REMOVE');
      expect(saved.single['note'], '');
      expect(saved.single['total_cost'], 30.0);

      // Existing sales are untouched by the upgrade.
      final sales = await upgraded.select('SELECT * FROM sale');
      expect(sales.single['paid_total'], isNull);
      expect(sales.single['total'], 40.0);
      await upgraded.close();
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
