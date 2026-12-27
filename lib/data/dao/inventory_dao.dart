import '../../core/date_time_strategy.dart';
import '../../domain/inventory/category.dart';
import '../../domain/inventory/product.dart';
import '../../domain/inventory/product_lot.dart';
import '../../domain/inventory/stock_adjustment.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for Inventory (port of `InventoryDao` / `InventoryDaoAndroid`).
abstract class InventoryDao {
  Future<int> addCategory(Category category);
  Future<List<Category>> getAllCategories();
  Future<Category?> getCategoryById(int id);
  Future<bool> editCategory(Category category);
  Future<bool> deleteCategory(int id);

  Future<int> addProduct(Product product);
  Future<List<Product>> getAllProduct([
    String condition = " WHERE status = 'ACTIVE'",
  ]);
  Future<List<Product>> getProductByName(String name);
  Future<Product?> getProductById(int id);
  Future<Product?> getProductByBarcode(String barcode);
  Future<bool> editProduct(Product product);
  Future<List<Product>> searchProduct(String search);

  Future<int> addProductLot(ProductLot productLot);
  Future<List<ProductLot>> getAllProductLot();
  Future<List<ProductLot>> getAllProductLotDuring(DateTime start, DateTime end);
  Future<List<ProductLot>> getProductLotByProductId(int id);
  Future<List<ProductLot>> getProductLotById(int id);

  Future<int> getStockSumById(int id);
  Future<double> getStockSumDoubleById(int id);
  Future<void> updateStockSum(int productId, double quantity);

  Future<int> addStockAdjustment(StockAdjustment adjustment);
  Future<List<StockAdjustment>> getAllStockAdjustments();
  Future<List<StockAdjustment>> getStockAdjustmentsDuring(
    DateTime start,
    DateTime end,
  );

  Future<void> clearProductCatalog();
  Future<void> clearStock();
  Future<void> suspendProduct(Product product);
  Future<void> removeProductCompletely(Product product);
}

class InventoryDaoImpl implements InventoryDao {
  InventoryDaoImpl(this._database);

  final Database _database;

  static const _tProduct = DatabaseContents.tableProductCatalog;
  static const _tStock = DatabaseContents.tableStock;
  static const _tStockSum = DatabaseContents.tableStockSum;
  static const _tCategory = DatabaseContents.tableCategory;
  static const _tSale = DatabaseContents.tableSale;
  static const _tLineItem = DatabaseContents.tableSaleLineItem;
  static const _tAdjustment = DatabaseContents.tableStockAdjustment;

  // ---------------------------------------------------------------- Categories

  @override
  Future<int> addCategory(Category category) {
    return _database.insert(_tCategory, {
      'name': category.name,
      'color': category.color,
    });
  }

  @override
  Future<List<Category>> getAllCategories() async {
    final rows = await _database.select('SELECT * FROM $_tCategory');
    final list = <Category>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      if (id == null) continue;
      list.add(
        Category(id, asString(row['name']) ?? '', asString(row['color']) ?? ''),
      );
    }
    return list;
  }

  @override
  Future<Category?> getCategoryById(int id) async {
    final rows = await _database.select(
      'SELECT * FROM $_tCategory WHERE _id = $id',
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return Category(
      asInt(row['_id']) ?? id,
      asString(row['name']) ?? '',
      asString(row['color']) ?? '',
    );
  }

  @override
  Future<bool> editCategory(Category category) {
    return _database.update(_tCategory, {
      '_id': category.id,
      'name': category.name,
      'color': category.color,
    });
  }

  @override
  Future<bool> deleteCategory(int id) => _database.delete(_tCategory, id);

  // ------------------------------------------------------------------ Products

  @override
  Future<int> addProduct(Product product) async {
    final id = await _database.insert(_tProduct, {
      'name': product.name,
      'barcode': product.barcode,
      'unit_price': product.unitPrice,
      'image_path': product.imagePath,
      'status': 'ACTIVE',
      'low_stock_threshold': product.lowStockThreshold,
      'category_id': product.categoryId,
      'is_pack': product.isPack ? 1 : 0,
      'pieces_per_pack': product.piecesPerPack,
      'piece_price': product.piecePrice,
    });

    await _database.insert(_tStockSum, {'_id': id, 'quantity': 0.0});

    return id;
  }

  List<Product> _toProductList(List<Map<String, Object?>> rows) {
    final list = <Product>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      if (id == null) continue;
      final isPack = asInt(row['is_pack']);
      final pieces = asInt(row['pieces_per_pack']);
      list.add(
        Product(
          id,
          asString(row['name']) ?? '',
          asString(row['barcode']) ?? '',
          asDouble(row['unit_price']) ?? 0.0,
          imagePath: asString(row['image_path']),
          lowStockThreshold: asInt(row['low_stock_threshold']) ?? 10,
          categoryId: row['category_id'] != null
              ? (asInt(row['category_id']) ?? -1)
              : -1,
          isPack: isPack != null && isPack == 1,
          piecesPerPack: pieces ?? 1,
          piecePrice: asDouble(row['piece_price']) ?? 0.0,
        ),
      );
    }
    return list;
  }

  @override
  Future<List<Product>> getAllProduct([
    String condition = " WHERE status = 'ACTIVE'",
  ]) async {
    final rows = await _database.select(
      'SELECT * FROM $_tProduct$condition ORDER BY name',
    );
    return _toProductList(rows);
  }

  Future<List<Product>> _getProductBy(String reference, String value) {
    return getAllProduct(" WHERE $reference = '$value' AND status = 'ACTIVE'");
  }

  Future<List<Product>> _getSimilarProductBy(String reference, String value) {
    return getAllProduct(
      " WHERE $reference LIKE '%$value%' AND status = 'ACTIVE'",
    );
  }

  @override
  Future<Product?> getProductByBarcode(String barcode) async {
    final list = await _getProductBy('barcode', barcode);
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<Product?> getProductById(int id) async {
    final list = await _getProductBy('_id', '$id');
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<bool> editProduct(Product product) {
    return _database.update(_tProduct, {
      '_id': product.id,
      'name': product.name,
      'barcode': product.barcode,
      'unit_price': product.unitPrice,
      'image_path': product.imagePath,
      'status': 'ACTIVE',
      'low_stock_threshold': product.lowStockThreshold,
      'category_id': product.categoryId,
      'is_pack': product.isPack ? 1 : 0,
      'pieces_per_pack': product.piecesPerPack,
      'piece_price': product.piecePrice,
    });
  }

  @override
  Future<List<Product>> getProductByName(String name) =>
      _getSimilarProductBy('name', name);

  @override
  Future<List<Product>> searchProduct(String search) {
    return getAllProduct(
      " WHERE (name LIKE '%$search%' OR barcode LIKE '%$search%') AND status = 'ACTIVE'",
    );
  }

  // --------------------------------------------------------------------- Stock

  @override
  Future<int> addProductLot(ProductLot productLot) async {
    final id = await _database.insert(_tStock, {
      'product_id': productLot.product.id,
      'quantity': productLot.quantity,
      'cost': productLot.unitCost,
      'date_added': productLot.dateAdded,
    });
    await updateStockSum(productLot.product.id, productLot.quantity);
    return id;
  }

  @override
  Future<List<ProductLot>> getAllProductLot() => _getAllProductLot('');

  Future<List<ProductLot>> _getAllProductLot(String condition) async {
    final rows = await _database.select('SELECT * FROM $_tStock$condition');
    final list = <ProductLot>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      final productId = asInt(row['product_id']);
      if (id == null || productId == null) continue;
      final product = await getProductById(productId);
      if (product != null) {
        list.add(
          ProductLot(
            id,
            asString(row['date_added']) ?? '',
            asDouble(row['quantity']) ?? 0.0,
            product,
            asDouble(row['cost']) ?? 0.0,
          ),
        );
      }
    }
    return list;
  }

  @override
  Future<List<ProductLot>> getProductLotByProductId(int id) =>
      _getAllProductLot(' WHERE product_id = $id');

  @override
  Future<List<ProductLot>> getProductLotById(int id) =>
      _getAllProductLot(' WHERE _id = $id');

  @override
  Future<List<ProductLot>> getAllProductLotDuring(
    DateTime start,
    DateTime end,
  ) {
    final startBound = DateTimeStrategy.getSQLDateFormat(start);
    final endBound = DateTimeStrategy.getSQLDateFormat(end);
    return _getAllProductLot(
      " WHERE date_added >= '$startBound' AND date_added <= '$endBound 23:59:59'",
    );
  }

  @override
  Future<int> getStockSumById(int id) async {
    final rows = await _database.select(
      'SELECT quantity FROM $_tStockSum WHERE _id = $id',
    );
    if (rows.isEmpty) return 0;
    return asInt(rows.first['quantity']) ?? 0;
  }

  @override
  Future<double> getStockSumDoubleById(int id) async {
    final rows = await _database.select(
      'SELECT quantity FROM $_tStockSum WHERE _id = $id',
    );
    if (rows.isEmpty) return 0.0;
    return asDouble(rows.first['quantity']) ?? 0.0;
  }

  @override
  Future<void> updateStockSum(int productId, double quantity) async {
    final currentQuantity = await getStockSumDoubleById(productId);
    await _database.update(_tStockSum, {
      '_id': productId,
      'quantity': currentQuantity + quantity,
    });
  }

  // -------------------------------------------------------- Stock adjustments

  @override
  Future<int> addStockAdjustment(StockAdjustment adjustment) {
    return _database.insert(_tAdjustment, {
      'product_id': adjustment.productId,
      'type': adjustment.type,
      'quantity': adjustment.quantity,
      'unit_cost': adjustment.unitCost,
      'total_cost': adjustment.totalCost,
      'reason': adjustment.reason,
      'note': adjustment.note,
      'date': adjustment.date,
    });
  }

  @override
  Future<List<StockAdjustment>> getAllStockAdjustments() =>
      _getStockAdjustments('');

  @override
  Future<List<StockAdjustment>> getStockAdjustmentsDuring(
    DateTime start,
    DateTime end,
  ) {
    final startBound = DateTimeStrategy.getSQLDateFormat(start);
    final endBound = DateTimeStrategy.getSQLDateFormat(end);
    return _getStockAdjustments(
      " WHERE date BETWEEN '$startBound 00:00:00' AND '$endBound 23:59:59'",
    );
  }

  Future<List<StockAdjustment>> _getStockAdjustments(String condition) async {
    final rows = await _database.select(
      'SELECT * FROM $_tAdjustment$condition ORDER BY date DESC, _id DESC',
    );
    final list = <StockAdjustment>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      final productId = asInt(row['product_id']);
      if (id == null || productId == null) continue;
      list.add(
        StockAdjustment(
          id,
          productId,
          asString(row['type']) ?? StockAdjustment.typeRemove,
          asDouble(row['quantity']) ?? 0.0,
          asDouble(row['unit_cost']) ?? 0.0,
          asDouble(row['total_cost']) ?? 0.0,
          asString(row['reason']) ?? StockAdjustment.reasonOther,
          asString(row['note']) ?? '',
          asString(row['date']) ?? '',
        ),
      );
    }
    return list;
  }

  @override
  Future<void> clearProductCatalog() =>
      _database.execute('DELETE FROM $_tProduct');

  @override
  Future<void> clearStock() async {
    await _database.execute('DELETE FROM $_tStock');
    await _database.execute('DELETE FROM $_tStockSum');
  }

  @override
  Future<void> suspendProduct(Product product) async {
    await _database.update(_tProduct, {
      '_id': product.id,
      'status': 'INACTIVE',
    });
  }

  /// Removes the product together with its stock, its line items in past sales
  /// and recalculates (or deletes) the affected sales.
  @override
  Future<void> removeProductCompletely(Product product) async {
    final productId = product.id;

    // 1. Delete from product_catalog
    await _database.execute('DELETE FROM $_tProduct WHERE _id = $productId');
    // 2. Delete from stock
    await _database.execute(
      'DELETE FROM $_tStock WHERE product_id = $productId',
    );
    // 3. Delete from stock_sum
    await _database.execute('DELETE FROM $_tStockSum WHERE _id = $productId');

    // 4. Find all sales that contain this product
    final saleRows = await _database.select(
      'SELECT DISTINCT sale_id FROM $_tLineItem WHERE product_id = $productId',
    );

    // 5. Delete line items for this product
    await _database.execute(
      'DELETE FROM $_tLineItem WHERE product_id = $productId',
    );

    // 6. Recalculate and update totals for those sales
    for (final row in saleRows) {
      final saleId = asInt(row['sale_id']);
      if (saleId == null) continue;

      final results = await _database.select(
        'SELECT SUM(quantity * unit_price) as new_total, SUM(quantity) as new_orders '
        'FROM $_tLineItem WHERE sale_id = $saleId',
      );

      if (results.isNotEmpty) {
        final res = results.first;
        final totalStr = asString(res['new_total']);
        final ordersStr = asString(res['new_orders']);

        if (totalStr == null || totalStr == '0' || totalStr == '0.0') {
          await _database.execute('DELETE FROM $_tSale WHERE _id = $saleId');
        } else {
          await _database.update(_tSale, {
            '_id': saleId,
            'total': double.tryParse(totalStr) ?? 0.0,
            'orders': double.tryParse(ordersStr ?? '')?.toInt() ?? 0,
          });
        }
      }
    }
  }
}
