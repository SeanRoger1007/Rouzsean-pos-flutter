import '../../data/dao/inventory_dao.dart';
import 'category.dart';
import 'product.dart';

/// ProductCatalog manages products and categories in the store.
class ProductCatalog {
  ProductCatalog(this._inventoryDao);

  final InventoryDao _inventoryDao;

  Future<int> addCategory(
    String name, {
    String color = '#888888',
    String icon = '',
  }) {
    return _inventoryDao.addCategory(Category.withoutId(name, color, icon));
  }

  Future<List<Category>> getAllCategories() => _inventoryDao.getAllCategories();

  Future<Category?> getCategoryById(int id) =>
      _inventoryDao.getCategoryById(id);

  Future<bool> editCategory(Category category) =>
      _inventoryDao.editCategory(category);

  Future<void> deleteCategory(int id) => _inventoryDao.deleteCategory(id);

  Future<int> addProduct(Product product) => _inventoryDao.addProduct(product);

  Future<List<Product>> getAllProduct() => _inventoryDao.getAllProduct();

  Future<List<Product>> getProductByName(String name) =>
      _inventoryDao.getProductByName(name);

  Future<Product?> getProductById(int id) => _inventoryDao.getProductById(id);

  Future<Product?> getProductByBarcode(String barcode) =>
      _inventoryDao.getProductByBarcode(barcode);

  Future<bool> editProduct(Product product) =>
      _inventoryDao.editProduct(product);

  Future<List<Product>> searchProduct(String search) =>
      _inventoryDao.searchProduct(search);

  Future<void> suspendProduct(Product product) =>
      _inventoryDao.suspendProduct(product);

  Future<void> clearProductCatalog() => _inventoryDao.clearProductCatalog();

  Future<void> removeProductCompletely(Product product) =>
      _inventoryDao.removeProductCompletely(product);
}
