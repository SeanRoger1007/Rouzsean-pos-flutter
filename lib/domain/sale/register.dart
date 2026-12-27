import '../../core/date_time_strategy.dart';
import '../../data/dao/sale_dao.dart';
import '../inventory/inventory.dart';
import '../inventory/line_item.dart';
import '../inventory/product.dart';
import '../inventory/stock.dart';
import 'sale.dart';

/// Handles all Sale processes for the current cart (port of `Register`).
class Register {
  Register._();

  static Register? _instance;
  static SaleDao? _saleDao;
  static Stock? _stock;

  Sale? _currentSale;

  static bool get isDaoSet => _saleDao != null;

  static void setSaleDao(SaleDao dao) {
    _saleDao = dao;
    _instance = null;
    _stock = null;
  }

  static Register get instance {
    if (_saleDao == null) {
      throw StateError('Sale DAO has not been set');
    }
    _stock ??= Inventory.instance.stock;
    return _instance ??= Register._();
  }

  SaleDao get _dao => _saleDao!;

  bool get hasSale => _currentSale != null;

  Sale? get currentSaleOrNull => _currentSale;

  /// Initiates a new Sale unless one is already in progress.
  Future<Sale> initiateSale(String startTime) async {
    if (_currentSale != null) return _currentSale!;
    _currentSale = await _dao.initiateSale(startTime);
    return _currentSale!;
  }

  Future<LineItem> addItem(
    Product product,
    double quantity, [
    bool asPiece = false,
  ]) async {
    if (_currentSale == null) {
      await initiateSale(DateTimeStrategy.getCurrentTime());
    }
    final sale = _currentSale!;
    final lineItem = sale.addLineItem(product, quantity, asPiece);

    if (lineItem.id == LineItem.undefined) {
      final lineId = await _dao.addLineItem(sale.id, lineItem);
      lineItem.id = lineId;
    } else {
      await _dao.updateLineItem(sale.id, lineItem);
    }
    return lineItem;
  }

  double getTotal() => _currentSale?.total ?? 0;

  /// Ends the current sale: persists it, then deducts sold quantities from stock.
  Future<void> endSale(String endTime) async {
    final sale = _currentSale;
    if (sale == null) return;
    await _dao.endSale(sale, endTime);
    for (final line in sale.allLineItem) {
      await _stock!.updateStockSum(line.product.id, -line.quantity);
    }
    _currentSale = null;
  }

  Future<Sale> getCurrentSale() async {
    if (_currentSale == null) {
      await initiateSale(DateTimeStrategy.getCurrentTime());
    }
    return _currentSale!;
  }

  Future<bool> setCurrentSale(int id) async {
    _currentSale = await _dao.getSaleById(id);
    return false;
  }

  /// Cancels the current sale.
  Future<void> cancelSale() async {
    final sale = _currentSale;
    if (sale == null) return;
    await _dao.cancelSale(sale, DateTimeStrategy.getCurrentTime());
    _currentSale = null;
  }

  Future<void> updateItem(
    int saleId,
    LineItem lineItem,
    double quantity,
    double priceAtSale,
  ) async {
    lineItem.unitPriceAtSale = priceAtSale;
    lineItem.quantity = quantity;
    await _dao.updateLineItem(saleId, lineItem);
  }

  Future<void> removeItem(LineItem lineItem) async {
    final sale = _currentSale;
    if (sale == null) return;
    await _dao.removeLineItem(lineItem.id);
    sale.removeItem(lineItem);
    if (sale.allLineItem.isEmpty) {
      await cancelSale();
    }
  }

  Future<void> removeProductFromCurrentSale(int productId) async {
    final sale = _currentSale;
    if (sale == null) return;
    for (final item in List<LineItem>.of(sale.allLineItem)) {
      if (item.product.id == productId) {
        await removeItem(item);
        break;
      }
    }
  }
}
