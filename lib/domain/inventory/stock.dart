import '../../data/dao/inventory_dao.dart';
import 'product.dart';
import 'product_lot.dart';

/// Import log of ProductLots coming in to the store (port of `Stock`).
class Stock {
  Stock(this._inventoryDao);

  final InventoryDao _inventoryDao;

  Future<bool> addProductLot(
    String dateAdded,
    double quantity,
    Product product,
    double cost,
  ) async {
    final lot = ProductLot(
      ProductLot.undefinedId,
      dateAdded,
      quantity,
      product,
      cost,
    );
    final id = await _inventoryDao.addProductLot(lot);
    return id != -1;
  }

  Future<List<ProductLot>> getProductLotByProductId(int id) =>
      _inventoryDao.getProductLotByProductId(id);

  Future<List<ProductLot>> getAllProductLot() =>
      _inventoryDao.getAllProductLot();

  Future<List<ProductLot>> getAllProductLotDuring(
    DateTime start,
    DateTime end,
  ) => _inventoryDao.getAllProductLotDuring(start, end);

  Future<int> getStockSumById(int id) => _inventoryDao.getStockSumById(id);

  Future<double> getStockSumDoubleById(int id) =>
      _inventoryDao.getStockSumDoubleById(id);

  Future<void> updateStockSum(int productId, double quantity) =>
      _inventoryDao.updateStockSum(productId, quantity);

  Future<void> clearStock() => _inventoryDao.clearStock();
}
