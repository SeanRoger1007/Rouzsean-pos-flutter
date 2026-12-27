import 'package:flutter_test/flutter_test.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/finance/finance_controller.dart';
import 'package:rouzsean_pos/domain/loading/loading_controller.dart';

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
    'loading restock/sell flows update provider balance and transactions',
    () async {
      final loading = LoadingController.instance;
      final cats = await loading.getAllCategories();
      expect(cats.map((c) => c.name).toList(), ['Globe', 'Smart']);

      final globe = cats.first;
      expect(globe.balance, 0);

      await loading.restock(globe, 500, 480);
      expect(globe.balance, 500);
      final stored = (await loading.getAllCategories()).firstWhere(
        (c) => c.id == globe.id,
      );
      expect(stored.balance, 500);

      // Selling more than the balance fails and leaves the balance untouched.
      expect(await loading.sell(globe, null, 600, 0, 'CASH'), isFalse);
      expect(globe.balance, 500);

      final subId = await loading.addSubCategory(globe.id, 'Go99', 99, 105);
      final promo = (await loading.getSubCategories(globe.id)).single;
      expect(promo.id, subId);
      expect(promo.name, 'Go99');
      expect(promo.cost, 99);
      expect(promo.price, 105);

      expect(
        await loading.sell(globe, promo, promo.cost, promo.price, 'GCASH'),
        isTrue,
      );
      expect(globe.balance, 401);

      final today = DateTimeStrategy.getCurrentTime();
      final day = today.split(' ').first;
      final sales = await loading.getLoadingProfits(day, day);
      expect(sales.length, 1);
      expect(sales.single.categoryId, globe.id);
      expect(sales.single.subCategoryId, subId);
      expect(sales.single.amountDeducted, 99);
      expect(sales.single.amountSold, 105);
      expect(sales.single.paymentMethod, 'GCASH');

      final restocks = await loading.getLoadingRestocks(day, day);
      expect(restocks.length, 1);
      expect(restocks.single.amountDeducted, 500);
      expect(restocks.single.amountPaid, 480);

      final newId = await loading.addCategory('DITO');
      expect(
        (await loading.getAllCategories()).any((c) => c.name == 'DITO'),
        isTrue,
      );
      await loading.deleteCategory(newId);
      expect(
        (await loading.getAllCategories()).any((c) => c.name == 'DITO'),
        isFalse,
      );
    },
  );

  test('restock lots log an Inventory expense and owner use deducts stock and cash once', () async {
    final capital = CapitalController.instance;
    await capital.setStoreCash(1000);
    final finance = FinanceController.instance;

    final product = await env.addProduct('Noodles', price: 15);
    final now = DateTimeStrategy.getCurrentTime();

    // RestockDialog: add lot + log Inventory expense.
    await env.inventory.stock.addProductLot(now, 10, product, 10);
    final invCat = await finance.findOrCreateCategory('Inventory', 'EXPENSE');
    await finance.addTransaction(
      invCat,
      100,
      now,
      'CASH',
      'Restock: Noodles (10 x 10.0)',
      'EXPENSE',
    );
    expect(await env.inventory.stock.getStockSumDoubleById(product.id), 10);
    expect(await capital.getStoreCash(), closeTo(900, 0.0001));

    // OwnerConsumptionPage._processAllSelections: take 3 units at average cost.
    final lots = await env.inventory.stock.getProductLotByProductId(product.id);
    final totalCost = lots.fold<double>(
      0,
      (s, l) => s + l.unitCost * l.quantity,
    );
    final totalQty = lots.fold<double>(0, (s, l) => s + l.quantity);
    final avgCost = totalCost / totalQty;
    expect(avgCost, 10);

    final ownerCat = await finance.findOrCreateCategory('OWNER_USE', 'EXPENSE');
    await env.inventory.stock.updateStockSum(product.id, -3);
    await finance.addTransaction(
      ownerCat,
      avgCost * 3,
      now,
      'CASH',
      '[PRODUCT_USE] [3] | Noodles',
      'EXPENSE',
    );
    expect(await env.inventory.stock.getStockSumDoubleById(product.id), 7);
    expect(await env.inventory.stock.getStockSumById(product.id), 7);
    expect(await capital.getStoreCash(), closeTo(870, 0.0001));

    // Money withdrawal: deducted exactly once by addTransaction.
    await finance.addTransaction(
      ownerCat,
      50,
      now,
      'CASH',
      '[MONEY_USE] [0] | Withdrawal',
      'EXPENSE',
    );
    expect(await capital.getStoreCash(), closeTo(820, 0.0001));

    // Loading use goes through GCash.
    final globe = (await LoadingController.instance.getAllCategories())
        .firstWhere((c) => c.name == 'Globe');
    await LoadingController.instance.restock(globe, 200, 200);
    await capital.setGcashBalance(500);
    final ok = await LoadingController.instance.sell(
      globe,
      null,
      100,
      0.0,
      'n/a',
    );
    expect(ok, isTrue);
    await finance.addTransaction(
      ownerCat,
      100,
      now,
      'GCASH',
      '[LOADING_USE] [0] | Globe Load',
      'EXPENSE',
    );
    expect(await capital.getGcashBalance(), closeTo(400, 0.0001));

    final txs = await finance.getTransactionsBetween(
      'EXPENSE',
      '2000-01-01',
      '2099-01-01',
    );
    final notes = txs.map((t) => t.notes).toList();
    expect(notes, contains('[PRODUCT_USE] [3] | Noodles'));
    expect(notes, contains('[MONEY_USE] [0] | Withdrawal'));
    expect(notes, contains('[LOADING_USE] [0] | Globe Load'));
    expect(
      await finance.getTotalAmountBetween(
        'EXPENSE',
        'CASH',
        '2000-01-01',
        '2099-01-01',
      ),
      closeTo(100 + 30 + 50, 0.0001),
    );
  });

  test('removing a product completely clears lots and stock', () async {
    final product = await env.addProduct('Chips', price: 12, stock: 8, cost: 9);
    expect(await env.inventory.stock.getStockSumDoubleById(product.id), 8);

    await env.inventory.productCatalog.removeProductCompletely(product);

    expect(
      await env.inventory.productCatalog.getProductById(product.id),
      isNull,
    );
    expect(
      await env.inventory.stock.getProductLotByProductId(product.id),
      isEmpty,
    );
    expect(await env.inventory.stock.getStockSumDoubleById(product.id), 0);
  });

  test(
    'categories and products can be added, edited, searched and deleted',
    () async {
      final catalog = env.inventory.productCatalog;
      final categoryId = await catalog.addCategory('Drinks', color: '#4CAF50');
      final category = (await catalog.getCategoryById(categoryId))!;
      expect(category.name, 'Drinks');
      expect(category.color, '#4CAF50');

      final product = await env.addProduct(
        'Sprite 1.5L',
        price: 95,
        categoryId: categoryId,
      );
      expect(product.categoryId, categoryId);
      expect(product.barcode, 'BC-Sprite 1.5L');

      expect((await catalog.searchProduct('sprite')).single.id, product.id);
      expect((await catalog.searchProduct('BC-Sprite')).single.id, product.id);
      expect(await catalog.getProductByBarcode('BC-Sprite 1.5L'), isNotNull);

      product.name = 'Sprite 1.5 Liter';
      product.unitPrice = 99.5;
      product.isPack = true;
      product.piecesPerPack = 6;
      product.piecePrice = 18;
      expect(await catalog.editProduct(product), isTrue);
      final edited = (await catalog.getProductById(product.id))!;
      expect(edited.name, 'Sprite 1.5 Liter');
      expect(edited.unitPrice, 99.5);
      expect(edited.isPack, isTrue);
      expect(edited.piecesPerPack, 6);
      expect(edited.piecePrice, 18);

      await catalog.deleteCategory(categoryId);
      expect(await catalog.getCategoryById(categoryId), isNull);
    },
  );
}
