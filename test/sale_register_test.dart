import 'package:flutter_test/flutter_test.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale_ledger.dart';

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await TestEnv.create();
  });

  tearDown(() async {
    await env.dispose();
  });

  test(
    'ringing up a sale persists it, computes totals and deducts stock',
    () async {
      final product = await env.addProduct(
        'Coke',
        price: 20,
        stock: 10,
        cost: 15,
      );
      final register = Register.instance;

      final sale = await register.initiateSale('2026-01-05 09:00:00');
      expect(sale.id, greaterThan(0));
      expect(register.hasSale, isTrue);

      await register.addItem(product, 2);
      await register.addItem(product, 1);
      expect(
        sale.allLineItem.length,
        1,
        reason: 'same product/mode merges into one line',
      );
      expect(sale.allLineItem.first.quantity, 3);
      expect(register.getTotal(), closeTo(60, 0.0001));

      sale.paymentMethod = 'CASH';
      sale.sellerName = 'Ana';
      await register.endSale('2026-01-05 09:05:00');
      expect(register.hasSale, isFalse);

      expect(await env.inventory.stock.getStockSumDoubleById(product.id), 7);

      final stored = await SaleLedger.instance.getSaleById(sale.id);
      expect(stored, isNotNull);
      expect(stored!.status, 'ENDED');
      expect(stored.paymentMethod, 'CASH');
      expect(stored.sellerName, 'Ana');
      expect(stored.startTime, '2026-01-05 09:00:00');
      expect(stored.endTime, '2026-01-05 09:05:00');
      expect(stored.total, closeTo(60, 0.0001));
      expect(stored.orders, 3);
      expect(stored.allLineItem.single.product.name, 'Coke');
      expect(stored.allLineItem.single.unitPriceAtSale, 20);

      final during = await SaleLedger.instance.getAllSaleDuring(
        DateTime.utc(2026, 1, 5),
        DateTime.utc(2026, 1, 5),
      );
      expect(during.length, 1);
      expect(during.single.total, closeTo(60, 0.0001));

      final otherDay = await SaleLedger.instance.getAllSaleDuring(
        DateTime.utc(2026, 1, 6),
        DateTime.utc(2026, 1, 6),
      );
      expect(otherDay, isEmpty);

      final summary = await SaleLedger.instance.getSaleSummaryDuring(
        DateTime.utc(2026, 1, 5),
        DateTime.utc(2026, 1, 5),
      );
      expect(summary.totalRevenue, closeTo(60, 0.0001));
      expect(summary.totalCost, closeTo(45, 0.0001));
      expect(summary.totalProfit, closeTo(15, 0.0001));
    },
  );

  test('pack products price whole packs and pieces separately', () async {
    final pack = await env.addProduct(
      'Piattos',
      price: 60,
      isPack: true,
      piecesPerPack: 6,
      piecePrice: 12,
      stock: 2,
    );
    final register = Register.instance;
    await register.initiateSale('2026-02-01 08:00:00');

    await register.addItem(pack, 1); // one whole pack
    await register.addItem(pack, 1 / 6, true); // one piece

    final sale = register.currentSaleOrNull!;
    expect(
      sale.allLineItem.length,
      2,
      reason: 'pack and piece lines stay separate',
    );
    expect(register.getTotal(), closeTo(72, 0.0001));
    expect(sale.orders, 1, reason: 'whole-number truncation of 1 + 0.1667');

    final packLine = sale.allLineItem.firstWhere((l) => !l.isPieceSale);
    expect(packLine.toMap()['quantity'], '1 Pk');
    expect(packLine.toMap()['price'], '60.00');

    final pieceLine = sale.allLineItem.firstWhere((l) => l.isPieceSale);
    expect(pieceLine.totalPriceAtSale, closeTo(12, 0.0001));
    expect(pieceLine.toMap()['quantity'], '1 Pc');
    expect(pieceLine.toMap()['price'], '12.00');

    await register.endSale('2026-02-01 08:01:00');
    expect(
      await env.inventory.stock.getStockSumDoubleById(pack.id),
      closeTo(2 - 1 - 1 / 6, 0.000001),
    );

    final stored = await SaleLedger.instance.getSaleById(sale.id);
    expect(stored!.total, closeTo(72, 0.0001));
    final storedPiece = stored.allLineItem.firstWhere((l) => l.isPieceSale);
    expect(storedPiece.isPieceSale, isTrue);
    expect(storedPiece.product.isPack, isTrue);
    expect(storedPiece.product.piecesPerPack, 6);
    expect(storedPiece.totalPriceAtSale, closeTo(12, 0.0001));
  });

  test('updateItem changes quantity and price of an existing line', () async {
    final product = await env.addProduct('Bread', price: 15, stock: 5);
    final register = Register.instance;
    final sale = await register.initiateSale('2026-02-02 08:00:00');
    final line = await register.addItem(product, 2);
    expect(register.getTotal(), closeTo(30, 0.0001));

    await register.updateItem(sale.id, line, 5, 12.5);
    expect(register.getTotal(), closeTo(62.5, 0.0001));

    final stored = await SaleLedger.instance.getSaleById(sale.id);
    expect(stored!.allLineItem.single.quantity, 5);
    expect(stored.allLineItem.single.unitPriceAtSale, 12.5);
    expect(stored.total, closeTo(62.5, 0.0001));
  });

  test(
    'removing the last item cancels the sale; endSale deducts merged pieces',
    () async {
      final product = await env.addProduct('Donut', price: 15, stock: 5);
      final register = Register.instance;
      final sale = await register.initiateSale('2026-02-03 08:00:00');
      final line = await register.addItem(product, 1);
      await register.removeItem(line);
      expect(register.hasSale, isFalse);

      final canceled = await SaleLedger.instance.getSaleById(sale.id);
      expect(canceled!.status, 'CANCELED');
      expect(await SaleLedger.instance.getAllSale(), isEmpty);
      expect(await env.inventory.stock.getStockSumDoubleById(product.id), 5);
    },
  );

  test('removing one of several products keeps the sale alive', () async {
    final a = await env.addProduct('A', price: 10, stock: 5);
    final b = await env.addProduct('B', price: 25, stock: 5);
    final register = Register.instance;
    final sale = await register.initiateSale('2026-02-04 08:00:00');
    await register.addItem(a, 1);
    await register.addItem(b, 1);
    await register.removeProductFromCurrentSale(a.id);
    expect(register.hasSale, isTrue);
    expect(sale.allLineItem.length, 1);
    expect(register.getTotal(), closeTo(25, 0.0001));
  });
}
