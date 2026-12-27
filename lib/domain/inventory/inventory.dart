import '../../data/dao/inventory_dao.dart';
import 'product_catalog.dart';
import 'stock.dart';

/// Service locator for ProductCatalog and Stock (singleton, like the original).
class Inventory {
  Inventory._(this._productCatalog, this._stock);

  static Inventory? _instance;
  static InventoryDao? _inventoryDao;

  final ProductCatalog _productCatalog;
  final Stock _stock;

  static bool get isDaoSet => _inventoryDao != null;

  static void setInventoryDao(InventoryDao dao) {
    _inventoryDao = dao;
    _instance = null;
  }

  static Inventory get instance {
    final dao = _inventoryDao;
    if (dao == null) {
      throw StateError('Inventory DAO has not been set');
    }
    return _instance ??= Inventory._(ProductCatalog(dao), Stock(dao));
  }

  ProductCatalog get productCatalog => _productCatalog;
  Stock get stock => _stock;
}
