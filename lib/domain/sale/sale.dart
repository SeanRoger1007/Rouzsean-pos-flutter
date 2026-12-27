import '../inventory/line_item.dart';
import '../inventory/product.dart';

/// Sale represents a sale operation (port of `Sale` / `QuickLoadSale`).
class Sale {
  Sale(this.id, this.startTime, [this.endTime])
    : status = '',
      paymentMethod = 'n/a',
      sellerName = 'Owner',
      items = [];

  Sale.full(
    this.id,
    this.startTime,
    this.endTime,
    this.status,
    this.paymentMethod,
    this.sellerName,
    this.items, {
    this.paidTotalValue,
    this.discount = 0,
    this.voided = false,
  });

  /// A sale loaded without its line items ("QuickLoadSale"); [total] and
  /// [orders] hold the stored summary values instead of being computed.
  Sale.quick(
    this.id,
    this.startTime,
    this.endTime,
    this.status,
    this.paymentMethod,
    this.sellerName,
    double this._storedTotal,
    int this._storedOrders, {
    this.paidTotalValue,
    this.discount = 0,
    this.voided = false,
  }) : items = null;

  final int id;
  String? startTime;
  String? endTime;
  String status;
  String paymentMethod;
  String sellerName;
  final List<LineItem>? items;

  /// Discount given at checkout (subtotal minus the amount charged).
  double discount = 0;

  /// Whether the sale was voided: its stock, money and utang were reversed.
  bool voided = false;

  double? _storedTotal;
  int? _storedOrders;

  /// Stored amount actually charged; null falls back to [total].
  double? paidTotalValue;

  /// Amount actually collected for the sale, after any discount. Falls back
  /// to [total] for sales recorded before discounts were stored.
  double get paidTotal => paidTotalValue ?? total;
  set paidTotal(double? value) => paidTotalValue = value;

  List<LineItem> get allLineItem => items ?? const [];

  /// Adds [quantity] of [product]. An existing line with the same product and
  /// the same pack/piece mode absorbs the quantity instead of a new line.
  LineItem addLineItem(
    Product product,
    double quantity, [
    bool asPiece = false,
  ]) {
    final list = items!;
    for (final lineItem in list) {
      if (lineItem.product.id == product.id &&
          lineItem.isPieceSale == asPiece) {
        lineItem.addQuantity(quantity);
        return lineItem;
      }
    }
    final lineItem = LineItem(product, quantity)..isPieceSale = asPiece;
    list.add(lineItem);
    return lineItem;
  }

  int size() => items?.length ?? 0;

  LineItem? getLineItemAt(int index) {
    final list = items;
    if (list != null && index >= 0 && index < list.length) return list[index];
    return null;
  }

  double get total {
    if (_storedTotal != null) return _storedTotal!;
    var amount = 0.0;
    for (final lineItem in allLineItem) {
      amount += lineItem.totalPriceAtSale;
    }
    return amount;
  }

  /// Total quantity, truncated to a whole number like the original `int += double`.
  int get orders {
    if (_storedOrders != null) return _storedOrders!;
    var orderCount = 0;
    for (final lineItem in allLineItem) {
      orderCount += lineItem.quantity.toInt();
    }
    return orderCount;
  }

  set quickTotals(({double total, int orders}) summary) {
    _storedTotal = summary.total;
    _storedOrders = summary.orders;
  }

  void removeItem(LineItem lineItem) {
    items?.remove(lineItem);
  }

  Map<String, String> toMap() => {
    'id': '$id',
    'startTime': startTime ?? '',
    'endTime': endTime ?? '',
    'status': status,
    'payment': paymentMethod,
    'total': '$total',
    'orders': '$orders',
    'seller_name': sellerName,
  };
}

/// Revenue / cost-of-goods summary of a period.
class SaleSummary {
  SaleSummary(this.totalRevenue, this.totalCost);

  final double totalRevenue;
  final double totalCost;

  double get totalProfit => totalRevenue - totalCost;
}
