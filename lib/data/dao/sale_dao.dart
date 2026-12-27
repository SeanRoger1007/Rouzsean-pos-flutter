import '../../core/date_time_strategy.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/line_item.dart';
import '../../domain/inventory/product.dart';
import '../../domain/sale/sale.dart';
import '../../domain/sale/sale_return.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for the Sale process (port of `SaleDao` / `SaleDaoAndroid`).
abstract class SaleDao {
  Future<SaleSummary> getSaleSummaryDuring(DateTime start, DateTime end);
  Future<Sale> initiateSale(String startTime);
  Future<void> endSale(Sale sale, String endTime);
  Future<int> addLineItem(int saleId, LineItem lineItem);
  Future<List<Sale>> getAllSale();
  Future<Sale?> getSaleById(int id);
  Future<void> clearSaleLedger();
  Future<List<LineItem>> getLineItem(int saleId);
  Future<void> updateLineItem(int saleId, LineItem lineItem);
  Future<List<Sale>> getAllSaleDuring(DateTime start, DateTime end);
  Future<void> cancelSale(Sale sale, String endTime);
  Future<void> removeLineItem(int id);

  /// Voids and refund records of one sale, oldest first.
  Future<List<SaleReturn>> getReturnsForSale(int saleId);

  /// Voids and refunds recorded in the period, oldest first.
  Future<List<SaleReturn>> getReturnsDuring(DateTime start, DateTime end);
  Future<int> addReturn({
    required int saleId,
    required String type,
    required double amount,
    required String account,
    required String reason,
    required String date,
  });
  Future<int> addReturnItem({
    required int returnId,
    required int saleId,
    required int lineItemId,
    required int productId,
    required double quantity,
    required double amount,
    required bool isPieceSale,
  });
  Future<bool> markSaleVoided(int saleId);
}

class SaleDaoImpl implements SaleDao {
  SaleDaoImpl(this._database);

  final Database _database;

  static const _tSale = DatabaseContents.tableSale;
  static const _tLineItem = DatabaseContents.tableSaleLineItem;
  static const _tStock = DatabaseContents.tableStock;
  static const _tReturn = DatabaseContents.tableSaleReturn;
  static const _tReturnItem = DatabaseContents.tableSaleReturnItem;

  @override
  Future<SaleSummary> getSaleSummaryDuring(DateTime start, DateTime end) async {
    final startBound = DateTimeStrategy.getSQLDateFormat(start);
    final endBound = DateTimeStrategy.getSQLDateFormat(end);

    // 1. Revenue: completed sales at the amount actually charged, minus the
    //    voids and refunds recorded in the period.
    final revRows = await _database.select(
      'SELECT SUM(COALESCE(paid_total, total)) as total_revenue FROM $_tSale '
      "WHERE status = 'ENDED' AND end_time BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59'",
    );
    final salesRevenue = revRows.isEmpty
        ? 0.0
        : (asDouble(revRows.first['total_revenue']) ?? 0.0);
    final returnRows = await _database.select(
      'SELECT SUM(amount) as refunded FROM $_tReturn '
      "WHERE date BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59'",
    );
    final refunded = returnRows.isEmpty
        ? 0.0
        : (asDouble(returnRows.first['refunded']) ?? 0.0);
    final totalRevenue = salesRevenue - refunded;

    // 2. Total cost (COGS): each line is valued at the latest lot cost of its
    //    product; returned quantities are credited back at the same cost.
    final costRows = await _database.select(
      'SELECT SUM(li.quantity * COALESCE(lot.cost, 0)) as total_cost '
      'FROM $_tLineItem li '
      'JOIN $_tSale s ON li.sale_id = s._id '
      'LEFT JOIN (SELECT product_id, cost FROM $_tStock GROUP BY product_id HAVING _id = MAX(_id)) lot '
      'ON li.product_id = lot.product_id '
      "WHERE s.status = 'ENDED' AND s.end_time BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59'",
    );
    final salesCost = costRows.isEmpty
        ? 0.0
        : (asDouble(costRows.first['total_cost']) ?? 0.0);
    final returnCostRows = await _database.select(
      'SELECT SUM(ri.quantity * COALESCE(lot.cost, 0)) as total_cost '
      'FROM $_tReturnItem ri '
      'JOIN $_tReturn r ON ri.return_id = r._id '
      'LEFT JOIN (SELECT product_id, cost FROM $_tStock GROUP BY product_id HAVING _id = MAX(_id)) lot '
      'ON ri.product_id = lot.product_id '
      "WHERE r.date BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59'",
    );
    final returnedCost = returnCostRows.isEmpty
        ? 0.0
        : (asDouble(returnCostRows.first['total_cost']) ?? 0.0);
    final totalCost = salesCost - returnedCost;

    return SaleSummary(totalRevenue, totalCost);
  }

  @override
  Future<Sale> initiateSale(String startTime) async {
    final id = await _database.insert(_tSale, {
      'start_time': startTime,
      'status': 'ON PROCESS',
      'payment': 'n/a',
      'total': 0.0,
      'orders': 0,
      'end_time': startTime,
    });
    return Sale(id, startTime);
  }

  @override
  Future<void> endSale(Sale sale, String endTime) async {
    await _database.update(_tSale, {
      '_id': sale.id,
      'status': 'ENDED',
      'payment': sale.paymentMethod,
      'total': sale.total,
      'orders': sale.orders,
      'start_time': sale.startTime,
      'end_time': endTime,
      'seller_name': sale.sellerName,
      'discount': sale.discount,
      'paid_total': sale.paidTotal,
    });
  }

  @override
  Future<int> addLineItem(int saleId, LineItem lineItem) {
    return _database.insert(_tLineItem, {
      'sale_id': saleId,
      'product_id': lineItem.product.id,
      'quantity': lineItem.quantity,
      'unit_price': lineItem.priceAtSale,
      'is_piece_sale': lineItem.isPieceSale ? 1 : 0,
    });
  }

  @override
  Future<void> updateLineItem(int saleId, LineItem lineItem) async {
    await _database.update(_tLineItem, {
      '_id': lineItem.id,
      'sale_id': saleId,
      'product_id': lineItem.product.id,
      'quantity': lineItem.quantity,
      'unit_price': lineItem.priceAtSale,
      'is_piece_sale': lineItem.isPieceSale ? 1 : 0,
    });
  }

  @override
  Future<List<Sale>> getAllSale() => _getAllSale(" WHERE status = 'ENDED'");

  @override
  Future<List<Sale>> getAllSaleDuring(DateTime start, DateTime end) {
    final startBound = DateTimeStrategy.getSQLDateFormat(start);
    final endBound = DateTimeStrategy.getSQLDateFormat(end);
    return _getAllSale(
      " WHERE end_time BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59' "
      "AND status = 'ENDED' ORDER BY end_time ASC",
    );
  }

  /// Loads sales WITHOUT line items (summary values come from the sale row).
  Future<List<Sale>> _getAllSale(String condition) async {
    final rows = await _database.select('SELECT * FROM $_tSale$condition');
    final list = <Sale>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      if (id == null) continue;

      // Handle both payment and payment_method columns for legacy support
      var payment = asString(row['payment']);
      payment ??= asString(row['payment_method']);
      payment ??= 'n/a';

      list.add(
        Sale.quick(
          id,
          asString(row['start_time']) ?? '',
          asString(row['end_time']) ?? '',
          asString(row['status']) ?? '',
          payment,
          asString(row['seller_name']) ?? 'Owner',
          asDouble(row['total']) ?? 0.0,
          asInt(row['orders']) ?? 0,
          paidTotalValue: asDouble(row['paid_total']),
          discount: asDouble(row['discount']) ?? 0.0,
          voided: (asInt(row['voided']) ?? 0) == 1,
        ),
      );
    }
    return list;
  }

  /// Loads a sale with its full line items.
  @override
  Future<Sale?> getSaleById(int id) async {
    final rows = await _database.select(
      'SELECT * FROM $_tSale WHERE _id = $id',
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final saleId = asInt(row['_id']) ?? id;

    var payment = asString(row['payment']);
    payment ??= asString(row['payment_method']);
    payment ??= 'n/a';

    return Sale.full(
      saleId,
      asString(row['start_time']) ?? '',
      asString(row['end_time']) ?? '',
      asString(row['status']) ?? '',
      payment,
      asString(row['seller_name']) ?? 'Owner',
      await getLineItem(saleId),
      paidTotalValue: asDouble(row['paid_total']),
      discount: asDouble(row['discount']) ?? 0.0,
      voided: (asInt(row['voided']) ?? 0) == 1,
    );
  }

  @override
  Future<List<LineItem>> getLineItem(int saleId) async {
    final rows = await _database.select(
      'SELECT * FROM $_tLineItem WHERE sale_id = $saleId',
    );
    final list = <LineItem>[];
    for (final row in rows) {
      final lineId = asInt(row['_id']);
      final productId = asInt(row['product_id']);
      if (lineId == null || productId == null) continue;

      Product? product;
      try {
        product = await Inventory.instance.productCatalog.getProductById(
          productId,
        );
      } catch (_) {
        product = null;
      }
      final unitPrice = asDouble(row['unit_price']) ?? 0.0;
      product ??= Product(productId, 'Unknown Product', '', unitPrice);

      final item = LineItem.withId(
        lineId,
        product,
        asDouble(row['quantity']) ?? 0.0,
        unitPrice,
      );
      final isPiece = asInt(row['is_piece_sale']);
      item.isPieceSale = isPiece != null && isPiece == 1;
      list.add(item);
    }
    return list;
  }

  @override
  Future<void> clearSaleLedger() async {
    await _database.execute('DELETE FROM $_tSale');
    await _database.execute('DELETE FROM $_tLineItem');
  }

  @override
  Future<void> cancelSale(Sale sale, String endTime) async {
    await _database.update(_tSale, {
      '_id': sale.id,
      'status': 'CANCELED',
      'payment': 'n/a',
      'total': sale.total,
      'orders': sale.orders,
      'start_time': sale.startTime,
      'end_time': endTime,
    });
  }

  @override
  Future<void> removeLineItem(int id) async {
    await _database.delete(_tLineItem, id);
  }

  @override
  Future<List<SaleReturn>> getReturnsForSale(int saleId) {
    return _getReturns(' WHERE sale_id = $saleId ORDER BY date ASC, _id ASC');
  }

  @override
  Future<List<SaleReturn>> getReturnsDuring(DateTime start, DateTime end) {
    final startBound = DateTimeStrategy.getSQLDateFormat(start);
    final endBound = DateTimeStrategy.getSQLDateFormat(end);
    return _getReturns(
      " WHERE date BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59' "
      'ORDER BY date ASC, _id ASC',
    );
  }

  Future<List<SaleReturn>> _getReturns(String condition) async {
    final rows = await _database.select('SELECT * FROM $_tReturn$condition');
    final list = <SaleReturn>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      final saleId = asInt(row['sale_id']);
      if (id == null || saleId == null) continue;
      final itemRows = await _database.select(
        'SELECT * FROM $_tReturnItem WHERE return_id = $id ORDER BY _id ASC',
      );
      final items = <SaleReturnItem>[];
      for (final itemRow in itemRows) {
        final itemId = asInt(itemRow['_id']);
        if (itemId == null) continue;
        items.add(
          SaleReturnItem(
            itemId,
            id,
            asInt(itemRow['sale_id']) ?? saleId,
            asInt(itemRow['line_item_id']) ?? -1,
            asInt(itemRow['product_id']) ?? -1,
            asDouble(itemRow['quantity']) ?? 0.0,
            asDouble(itemRow['amount']) ?? 0.0,
            (asInt(itemRow['is_piece_sale']) ?? 0) == 1,
          ),
        );
      }
      list.add(
        SaleReturn(
          id,
          saleId,
          asString(row['type']) ?? '',
          asDouble(row['amount']) ?? 0.0,
          asString(row['account']) ?? '',
          asString(row['reason']) ?? '',
          asString(row['date']) ?? '',
          items,
        ),
      );
    }
    return list;
  }

  @override
  Future<int> addReturn({
    required int saleId,
    required String type,
    required double amount,
    required String account,
    required String reason,
    required String date,
  }) {
    return _database.insert(_tReturn, {
      'sale_id': saleId,
      'type': type,
      'amount': amount,
      'account': account,
      'reason': reason,
      'date': date,
    });
  }

  @override
  Future<int> addReturnItem({
    required int returnId,
    required int saleId,
    required int lineItemId,
    required int productId,
    required double quantity,
    required double amount,
    required bool isPieceSale,
  }) {
    return _database.insert(_tReturnItem, {
      'return_id': returnId,
      'sale_id': saleId,
      'line_item_id': lineItemId,
      'product_id': productId,
      'quantity': quantity,
      'amount': amount,
      'is_piece_sale': isPieceSale ? 1 : 0,
    });
  }

  @override
  Future<bool> markSaleVoided(int saleId) {
    return _database.update(_tSale, {'_id': saleId, 'voided': 1});
  }
}
