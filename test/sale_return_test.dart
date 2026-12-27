import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/data/sqlite_database.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale.dart';
import 'package:rouzsean_pos/domain/sale/sale_ledger.dart';
import 'package:rouzsean_pos/domain/sale/sale_return.dart';
import 'package:rouzsean_pos/domain/sale/sale_return_controller.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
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

  /// Rings up a sale the way checkout does (stock deducted, money added to
  /// the matching account) and returns its id.
  Future<int> ringUp(
    List<(Product, double, bool)> items, {
    String method = 'CASH',
    double discount = 0,
  }) async {
    final register = Register.instance;
    final sale = await register.initiateSale(DateTimeStrategy.getCurrentTime());
    for (final item in items) {
      await register.addItem(item.$1, item.$2, item.$3);
    }
    sale.paymentMethod = method;
    sale.sellerName = 'Owner';
    sale.paidTotal = roundMoney(sale.total - discount);
    sale.discount = discount;
    await register.endSale(DateTimeStrategy.getCurrentTime());
    final capital = CapitalController.instance;
    if (method == 'CASH') {
      await capital.setStoreCash(await capital.getStoreCash() + sale.paidTotal);
    } else if (method == 'GCASH') {
      await capital.setGcashBalance(
        await capital.getGcashBalance() + sale.paidTotal,
      );
    }
    return sale.id;
  }

  Future<SaleSummary> todaySummary() {
    final now = DateTimeStrategy.now();
    return SaleLedger.instance.getSaleSummaryDuring(now, now);
  }

  test('voiding a cash sale restores stock, reverses cash and removes it from revenue', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
    final capital = CapitalController.instance;
    await capital.setStoreCash(100);

    final saleId = await ringUp([(coke, 2.0, false)]);
    expect(await capital.getStoreCash(), closeTo(140, 0.0001));
    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 8);
    var summary = await todaySummary();
    expect(summary.totalRevenue, closeTo(40, 0.0001));
    expect(summary.totalCost, closeTo(30, 0.0001));
    expect(summary.totalProfit, closeTo(10, 0.0001));

    final returns = SaleReturnController.instance;
    expect(
      await returns.voidSale(saleId: saleId, reason: '  wrong entry  '),
      isNull,
    );

    // Stock back, cash reversed, sale flagged and still on record.
    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 10);
    expect(await capital.getStoreCash(), closeTo(100, 0.0001));
    final sale = await SaleLedger.instance.getSaleById(saleId);
    expect(sale!.voided, isTrue);
    expect(sale.status, 'ENDED');
    expect(sale.paidTotal, closeTo(40, 0.0001));

    final stored = await returns.getReturnsForSale(saleId);
    expect(stored.length, 1);
    final entry = stored.single;
    expect(entry.isVoid, isTrue);
    expect(entry.amount, closeTo(40, 0.0001));
    expect(entry.account, 'CASH');
    expect(entry.reason, 'wrong entry');
    expect(entry.date, isNotEmpty);
    expect(entry.items.single.productId, coke.id);
    expect(entry.items.single.quantity, 2);
    expect(entry.items.single.amount, closeTo(40, 0.0001));

    summary = await todaySummary();
    expect(summary.totalRevenue, closeTo(0, 0.0001));
    expect(summary.totalCost, closeTo(0, 0.0001));
    expect(summary.totalProfit, closeTo(0, 0.0001));

    // History still lists the voided sale so it can be inspected.
    final today = DateTimeStrategy.now();
    final listed = await SaleLedger.instance.getAllSaleDuring(today, today);
    expect(listed.single.voided, isTrue);

    expect(
      await returns.voidSale(saleId: saleId),
      'This sale has already been voided',
    );
    expect(await returns.voidSale(saleId: 9999), 'Sale not found');
  });

  test(
    'partial refunds return items, money and revenue until fully refunded',
    () async {
      final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      final sprite = await env.addProduct(
        'Sprite',
        price: 15,
        stock: 5,
        cost: 10,
      );
      final capital = CapitalController.instance;
      await capital.setStoreCash(100);

      final saleId = await ringUp([(coke, 3.0, false), (sprite, 2.0, false)]);
      // 3 x 20 + 2 x 15 = 90.
      expect(await capital.getStoreCash(), closeTo(190, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 7);
      expect(await env.inventory.stock.getStockSumDoubleById(sprite.id), 3);

      final sale = (await SaleLedger.instance.getSaleById(saleId))!;
      final cokeLine = sale.allLineItem.firstWhere(
        (l) => l.product.id == coke.id,
      );
      final spriteLine = sale.allLineItem.firstWhere(
        (l) => l.product.id == sprite.id,
      );
      final returns = SaleReturnController.instance;

      // Nothing selected or too many pieces is rejected.
      expect(
        await returns.refundItems(saleId: saleId, quantities: {}),
        'Select at least one item to refund',
      );
      expect(
        await returns.refundItems(saleId: saleId, quantities: {cokeLine.id: 4}),
        'Coke: only 3 left to refund',
      );
      expect(await capital.getStoreCash(), closeTo(190, 0.0001));

      // Return one Coke.
      expect(
        await returns.refundItems(
          saleId: saleId,
          quantities: {cokeLine.id: 1},
          reason: 'flat',
        ),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(170, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 8);
      var summary = await todaySummary();
      // Revenue 90 - 20 = 70; cost (3 - 1) x 15 + 2 x 10 = 50.
      expect(summary.totalRevenue, closeTo(70, 0.0001));
      expect(summary.totalCost, closeTo(50, 0.0001));
      expect(summary.totalProfit, closeTo(20, 0.0001));

      // Return both Sprites, then the two remaining Cokes.
      expect(
        await returns.refundItems(
          saleId: saleId,
          quantities: {spriteLine.id: 2},
        ),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(140, 0.0001));
      expect(
        await returns.refundItems(saleId: saleId, quantities: {cokeLine.id: 2}),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(100, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 10);
      expect(await env.inventory.stock.getStockSumDoubleById(sprite.id), 5);

      final stored = await returns.getReturnsForSale(saleId);
      expect(stored.length, 3);
      expect(stored.map((r) => r.amount).toList(), [20, 30, 40]);
      expect(stored.every((r) => r.isRefund), isTrue);
      expect(stored.first.reason, 'flat');
      expect(stored.first.items.single.quantity, 1);

      summary = await todaySummary();
      expect(summary.totalRevenue, closeTo(0, 0.0001));
      expect(summary.totalCost, closeTo(0, 0.0001));

      final state = SaleRefundState(
        (await SaleLedger.instance.getSaleById(saleId))!,
        stored,
      );
      expect(state.fullyRefunded, isTrue);
      expect(state.remainingAmount, 0);
      expect(
        await returns.refundItems(saleId: saleId, quantities: {cokeLine.id: 1}),
        'Coke: only 0 left to refund',
      );
      expect(
        await returns.voidSale(saleId: saleId),
        'This sale has already been fully refunded',
      );
      final reloaded = (await SaleLedger.instance.getSaleById(saleId))!;
      expect(reloaded.voided, isFalse);
    },
  );

  test(
    'refunding a discounted sale gives back the discounted amount',
    () async {
      final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      final capital = CapitalController.instance;
      await capital.setStoreCash(100);

      // 2 Coke = ₱40 with a ₱5 discount -> ₱35 charged.
      final saleId = await ringUp([(coke, 2.0, false)], discount: 5);
      expect(await capital.getStoreCash(), closeTo(135, 0.0001));
      final sale = (await SaleLedger.instance.getSaleById(saleId))!;
      expect(sale.total, closeTo(40, 0.0001));
      expect(sale.discount, closeTo(5, 0.0001));
      expect(sale.paidTotal, closeTo(35, 0.0001));
      final line = sale.allLineItem.single;

      final returns = SaleReturnController.instance;
      final state = SaleRefundState(sale, const []);
      expect(state.amountFor({line.id: 1}), closeTo(17.5, 0.0001));
      expect(state.amountFor({line.id: 2}), closeTo(35, 0.0001));

      // Refund one of the two Cokes: half of the discounted value.
      expect(
        await returns.refundItems(saleId: saleId, quantities: {line.id: 1}),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(117.5, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 9);

      // Voiding the rest reverses exactly what is left (₱17.50, not ₱20).
      expect(await returns.voidSale(saleId: saleId), isNull);
      expect(await capital.getStoreCash(), closeTo(100, 0.0001));
      expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 10);
      final stored = await returns.getReturnsForSale(saleId);
      expect(stored.length, 2);
      expect(stored.last.isVoid, isTrue);
      expect(stored.last.amount, closeTo(17.5, 0.0001));
      final summary = await todaySummary();
      expect(summary.totalRevenue, closeTo(0, 0.0001));

      // Refunding every unit at once gives back exactly the ₱35 paid.
      final secondId = await ringUp([(coke, 2.0, false)], discount: 5);
      expect(await capital.getStoreCash(), closeTo(135, 0.0001));
      final secondLine = (await SaleLedger.instance.getSaleById(secondId))!
          .allLineItem
          .single;
      expect(
        await returns.refundItems(
          saleId: secondId,
          quantities: {secondLine.id: 2},
        ),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(100, 0.0001));
      final storedSecond = await returns.getReturnsForSale(secondId);
      expect(storedSecond.single.amount, closeTo(35, 0.0001));
      expect(storedSecond.single.items.single.amount, closeTo(35, 0.0001));
    },
  );

  test('gcash refunds come out of gcash and utang refunds lower the customer ledger', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
    final capital = CapitalController.instance;
    await capital.setGcashBalance(500);

    // GCash sale voided back into the GCash balance.
    final gcashSale = await ringUp([(coke, 1.0, false)], method: 'GCASH');
    expect(await capital.getGcashBalance(), closeTo(520, 0.0001));
    final returns = SaleReturnController.instance;
    expect(await returns.voidSale(saleId: gcashSale), isNull);
    expect(await capital.getGcashBalance(), closeTo(500, 0.0001));
    expect(await capital.getStoreCash(), 0);

    // Utang sale refunded in two steps: no money moves, utang shrinks.
    final customers = CustomerController.instance;
    final nena = (await customers.addCustomer('Aling Nena', ''))!;
    final utangSale = await ringUp([(coke, 2.0, false)], method: 'UTANG');
    await customers.recordCharge(
      customerId: nena.id,
      saleId: utangSale,
      amount: 40,
    );
    expect(await customers.getBalance(nena.id), closeTo(40, 0.0001));
    final line = (await SaleLedger.instance.getSaleById(utangSale))!
        .allLineItem
        .single;

    expect(
      await returns.refundItems(
        saleId: utangSale,
        quantities: {line.id: 1},
        reason: 'damaged',
      ),
      isNull,
    );
    expect(await customers.getBalance(nena.id), closeTo(20, 0.0001));
    expect(await capital.getStoreCash(), 0);
    expect(await capital.getGcashBalance(), closeTo(500, 0.0001));
    final entries = await customers.getEntries(nena.id);
    expect(entries.first.isReturn, isTrue);
    expect(entries.first.amount, closeTo(20, 0.0001));
    expect(entries.first.saleId, utangSale);
    expect(entries.first.note, 'damaged');
    expect(entries.last.isCharge, isTrue);

    expect(
      await returns.refundItems(saleId: utangSale, quantities: {line.id: 1}),
      isNull,
    );
    expect(await customers.getBalance(nena.id), closeTo(0, 0.0001));
    expect(await customers.getTotalOutstanding(), 0);
    expect(
      await returns.voidSale(saleId: utangSale),
      'This sale has already been fully refunded',
    );

    // Once the customer has paid part of the utang, the sale cannot be
    // reversed: the balance would go negative.
    final secondSale = await ringUp([(coke, 2.0, false)], method: 'UTANG');
    await customers.recordCharge(
      customerId: nena.id,
      saleId: secondSale,
      amount: 40,
    );
    await customers.recordPayment(
      customerId: nena.id,
      amount: 30,
      account: 'CASH',
    );
    expect(await customers.getBalance(nena.id), closeTo(10, 0.0001));
    expect(await capital.getStoreCash(), closeTo(30, 0.0001));
    final stockBefore = await env.inventory.stock.getStockSumDoubleById(
      coke.id,
    );
    expect(
      await returns.voidSale(saleId: secondSale),
      'Aling Nena only owes ₱10.00 now; cannot reverse ₱40.00',
    );
    expect(
      (await SaleLedger.instance.getSaleById(secondSale))!.voided,
      isFalse,
    );
    expect(
      await env.inventory.stock.getStockSumDoubleById(coke.id),
      stockBefore,
    );
    expect(await returns.getReturnsForSale(secondSale), isEmpty);
    expect(await customers.getBalance(nena.id), closeTo(10, 0.0001));
  });

  test(
    'piece sales are refunded per piece and restore the pack fraction to stock',
    () async {
      final pack = await env.addProduct(
        'Piattos',
        price: 60,
        stock: 2,
        cost: 45,
        isPack: true,
        piecesPerPack: 6,
        piecePrice: 12,
      );
      final capital = CapitalController.instance;
      await capital.setStoreCash(100);

      final saleId = await ringUp([(pack, 1.0, false), (pack, 1 / 6, true)]);
      // One pack (₱60) + one piece (₱12) = ₱72.
      expect(await capital.getStoreCash(), closeTo(172, 0.0001));
      expect(
        await env.inventory.stock.getStockSumDoubleById(pack.id),
        closeTo(2 - 1 - 1 / 6, 0.000001),
      );

      final sale = (await SaleLedger.instance.getSaleById(saleId))!;
      final packLine = sale.allLineItem.firstWhere((l) => !l.isPieceSale);
      final pieceLine = sale.allLineItem.firstWhere((l) => l.isPieceSale);
      final returns = SaleReturnController.instance;

      // Refund the single piece: stock comes back as 1/6 of a pack.
      expect(
        await returns.refundItems(
          saleId: saleId,
          quantities: {pieceLine.id: 1 / 6},
        ),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(160, 0.0001));
      expect(
        await env.inventory.stock.getStockSumDoubleById(pack.id),
        closeTo(1.0, 0.000001),
      );
      final firstReturn = await returns.getReturnsForSale(saleId);
      expect(firstReturn.single.items.single.isPieceSale, isTrue);
      expect(
        firstReturn.single.items.single.quantity,
        closeTo(1 / 6, 0.000001),
      );
      expect(firstReturn.single.amount, closeTo(12, 0.0001));

      // Refund the whole pack, then nothing is left.
      expect(
        await returns.refundItems(saleId: saleId, quantities: {packLine.id: 1}),
        isNull,
      );
      expect(await capital.getStoreCash(), closeTo(100, 0.0001));
      expect(
        await env.inventory.stock.getStockSumDoubleById(pack.id),
        closeTo(2.0, 0.000001),
      );
      expect(
        await returns.refundItems(saleId: saleId, quantities: {packLine.id: 1}),
        'Piattos: only 0 pk left to refund',
      );
    },
  );

  test('databases from schema version 27 gain the return tables and sale columns on upgrade', () async {
    ffi.sqfliteFfiInit();
    sqf.databaseFactory = ffi.databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('rouzsean_pos_upgrade28_');
    final path = p.join(dir.path, 'POS.db');
    try {
      // Simulate a POS.db written by the previous version (schema 27).
      final old = await sqf.openDatabase(
        path,
        options: sqf.OpenDatabaseOptions(
          version: 27,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE sale (_id INTEGER PRIMARY KEY, start_time TEXT, end_time TEXT, status TEXT, payment TEXT, total DOUBLE, orders INTEGER, seller_name TEXT DEFAULT \'Owner\');',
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
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name IN ('sale_return', 'sale_return_item') ORDER BY name",
      );
      expect(tables.map((r) => r['name']).toList(), [
        'sale_return',
        'sale_return_item',
      ]);
      final columns = await upgraded.select('PRAGMA table_info(sale)');
      final names = columns.map((r) => r['name']).toSet();
      expect(names.containsAll(['discount', 'paid_total', 'voided']), isTrue);

      // The old sale row keeps working: paid_total stays null (falls back
      // to total) and voided defaults to 0.
      final rows = await upgraded.select('SELECT * FROM sale');
      expect(rows.single['paid_total'], isNull);
      expect(rows.single['voided'], 0);
      expect(rows.single['total'], 40.0);

      await upgraded.execute(
        "INSERT INTO sale_return (sale_id, type, amount, account, reason, date) VALUES (1, 'VOID', 40.0, 'CASH', '', '2026-01-05 10:00:00')",
      );
      final saved = await upgraded.select('SELECT * FROM sale_return');
      expect(saved.single['type'], 'VOID');
      await upgraded.close();
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
