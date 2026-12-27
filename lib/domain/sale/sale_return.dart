import '../inventory/line_item.dart';
import 'sale.dart';

/// Rounds a peso amount to the nearest centavo.
double roundMoney(double value) => (value * 100).roundToDouble() / 100;

/// A void or refund recorded against a completed sale.
class SaleReturn {
  SaleReturn(
    this.id,
    this.saleId,
    this.type,
    this.amount,
    this.account,
    this.reason,
    this.date,
    this.items,
  );

  static const String typeVoid = 'VOID';
  static const String typeRefund = 'REFUND';

  final int id;
  final int saleId;

  /// [typeVoid] for a whole-sale void or [typeRefund] for returned items.
  final String type;

  /// Money or utang reversed by this event (after any discount).
  final double amount;

  /// How the original sale was paid: 'CASH', 'GCASH' or 'UTANG'.
  final String account;

  final String reason;

  /// SQL date-time string in Philippine time.
  final String date;

  final List<SaleReturnItem> items;

  bool get isVoid => type == typeVoid;
  bool get isRefund => type == typeRefund;
}

/// One returned line of a [SaleReturn]. [quantity] uses the same units as the
/// sale line: packs for whole-pack lines, pack fractions for piece sales.
class SaleReturnItem {
  SaleReturnItem(
    this.id,
    this.returnId,
    this.saleId,
    this.lineItemId,
    this.productId,
    this.quantity,
    this.amount,
    this.isPieceSale,
  );

  final int id;
  final int returnId;
  final int saleId;
  final int lineItemId;
  final int productId;
  final double quantity;
  final double amount;
  final bool isPieceSale;
}

/// What is still refundable on a sale, given the voids and refunds that have
/// already been recorded against it.
class SaleRefundState {
  SaleRefundState(this.sale, this.returns);

  final Sale sale;
  final List<SaleReturn> returns;

  /// Total already reversed by earlier voids/refunds.
  double get returnedAmount {
    var sum = 0.0;
    for (final r in returns) {
      sum += r.amount;
    }
    return roundMoney(sum);
  }

  /// What is left of the amount actually paid.
  double get remainingAmount {
    final left = roundMoney(sale.paidTotal - returnedAmount);
    return left < 0 ? 0 : left;
  }

  /// Quantity already reversed per sale line id.
  Map<int, double> get returnedQtyByLine {
    final map = <int, double>{};
    for (final r in returns) {
      for (final item in r.items) {
        map.update(
          item.lineItemId,
          (value) => value + item.quantity,
          ifAbsent: () => item.quantity,
        );
      }
    }
    return map;
  }

  double remainingQty(LineItem line, [Map<int, double>? returnedByLine]) {
    final returned = returnedByLine ?? returnedQtyByLine;
    final left = line.quantity - (returned[line.id] ?? 0.0);
    return left <= 1e-6 ? 0 : left;
  }

  /// Whether every line has been fully returned.
  bool get allReturned {
    final returned = returnedQtyByLine;
    for (final line in sale.allLineItem) {
      if (remainingQty(line, returned) > 0) return false;
    }
    return true;
  }

  bool get fullyRefunded => allReturned && remainingAmount <= 0.005;

  /// Refund amount for [qtyByLine] (line id to quantity in line units). Any
  /// discount on the sale is shared over the lines by value, and returning
  /// every remaining unit gives back exactly [remainingAmount].
  double amountFor(Map<int, double> qtyByLine) {
    final subtotal = sale.total;
    final paid = sale.paidTotal;
    final returned = returnedQtyByLine;
    var raw = 0.0;
    var coversEverything = true;
    for (final line in sale.allLineItem) {
      final left = remainingQty(line, returned);
      final qty = qtyByLine[line.id] ?? 0.0;
      if (qty <= 0) {
        if (left > 0) coversEverything = false;
        continue;
      }
      if (qty < left - 1e-6) coversEverything = false;
      if (line.quantity > 0) {
        final selected = qty > left ? left : qty;
        raw += line.totalPriceAtSale * (selected / line.quantity);
      }
    }
    if (raw <= 0) return 0;
    if (coversEverything) return remainingAmount;
    final amount = roundMoney(subtotal > 0 ? raw * paid / subtotal : raw);
    return amount > remainingAmount ? remainingAmount : amount;
  }
}
