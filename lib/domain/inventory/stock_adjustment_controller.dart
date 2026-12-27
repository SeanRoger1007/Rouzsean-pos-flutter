import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../data/dao/inventory_dao.dart';
import 'inventory.dart';
import 'product.dart';
import 'stock_adjustment.dart';

/// Records stock adjustments — write-offs (damaged, expired, lost) and stock
/// added back (found stock, corrections) — without a sale.
///
/// A write-off lowers stock on hand and is valued at the product's average
/// purchase cost; it counts as an inventory expense but no cash moves. Stock
/// added back raises stock on hand at the same average cost and is neither
/// income nor expense.
class StockAdjustmentController {
  StockAdjustmentController._(this._dao);

  static StockAdjustmentController? _instance;
  static InventoryDao? _inventoryDao;

  static void init(InventoryDao dao) {
    _inventoryDao = dao;
    _instance = null;
  }

  static StockAdjustmentController get instance =>
      _instance ??= StockAdjustmentController._(_inventoryDao!);

  final InventoryDao _dao;

  Future<List<StockAdjustment>> getAllAdjustments() =>
      _dao.getAllStockAdjustments();

  Future<List<StockAdjustment>> getAdjustmentsDuring(
    DateTime start,
    DateTime end,
  ) => _dao.getStockAdjustmentsDuring(start, end);

  /// Average purchase cost per product unit from the product's lots.
  Future<double> averageCost(int productId) async {
    final lots = await Inventory.instance.stock.getProductLotByProductId(
      productId,
    );
    if (lots.isEmpty) return 0;
    var totalCost = 0.0;
    var totalQty = 0.0;
    for (final lot in lots) {
      totalCost += lot.unitCost * lot.quantity;
      totalQty += lot.quantity;
    }
    return totalQty > 0 ? totalCost / totalQty : 0;
  }

  /// Short stock quantity label: "8", "2 pk", "1 pk 2 pc" or "4 pc".
  static String quantityLabel(Product product, double quantity) {
    if (product.isPack && product.piecesPerPack > 1) {
      final pieces = (quantity * product.piecesPerPack).round();
      final packs = pieces ~/ product.piecesPerPack;
      final rest = pieces % product.piecesPerPack;
      if (packs > 0 && rest > 0) return '$packs pk $rest pc';
      if (packs > 0) return '$packs pk';
      return '$rest pc';
    }
    return formatQty(quantity);
  }

  static double _round2(double value) => (value * 100).roundToDouble() / 100;

  /// Applies an adjustment. [quantity] is in product units (packs; pieces are
  /// passed as pack fractions). Returns null on success or why it was rejected.
  Future<String?> adjust({
    required int productId,
    required String type,
    required double quantity,
    required String reason,
    String note = '',
  }) async {
    if (quantity.isNaN || quantity.isInfinite || quantity <= 0) {
      return 'Quantity must be greater than zero';
    }
    final product = await Inventory.instance.productCatalog.getProductById(
      productId,
    );
    if (product == null) return 'Product not found';
    final removing = type == StockAdjustment.typeRemove;
    final stock = Inventory.instance.stock;
    final onHand = await stock.getStockSumDoubleById(productId);
    if (removing && quantity > onHand + 1e-6) {
      return 'Not enough stock: only ${quantityLabel(product, onHand)} on hand';
    }
    final unitCost = await averageCost(productId);
    final adjustment = StockAdjustment(
      -1,
      productId,
      removing ? StockAdjustment.typeRemove : StockAdjustment.typeAdd,
      quantity,
      unitCost,
      _round2(quantity * unitCost),
      reason,
      note.trim(),
      DateTimeStrategy.getCurrentTime(),
    );
    final id = await _dao.addStockAdjustment(adjustment);
    if (id <= 0) return 'Could not save the adjustment';
    await stock.updateStockSum(productId, removing ? -quantity : quantity);
    return null;
  }
}
