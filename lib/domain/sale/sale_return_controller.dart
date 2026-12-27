import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../data/dao/sale_dao.dart';
import '../capital/capital_controller.dart';
import '../inventory/inventory.dart';
import '../inventory/line_item.dart';
import '../utang/customer_controller.dart';
import 'sale.dart';
import 'sale_return.dart';

/// Voids and item refunds for completed sales.
///
/// A void reverses whatever is left of a whole sale; a refund returns selected
/// quantities of one or more lines. Both put the stock back, give the money
/// back to the account the sale was paid into (or reduce the customer's
/// utang) and lower the revenue and cost of goods of the day they are made.
class SaleReturnController {
  SaleReturnController._(this._dao);

  static SaleReturnController? _instance;
  static SaleDao? _saleDao;

  static void init(SaleDao dao) {
    _saleDao = dao;
    _instance = null;
  }

  static SaleReturnController get instance =>
      _instance ??= SaleReturnController._(_saleDao!);

  final SaleDao _dao;

  Future<List<SaleReturn>> getReturnsForSale(int saleId) =>
      _dao.getReturnsForSale(saleId);

  Future<List<SaleReturn>> getReturnsDuring(DateTime start, DateTime end) =>
      _dao.getReturnsDuring(start, end);

  /// Voids the sale: restores every remaining item to stock, reverses the
  /// remaining amount charged and marks the sale voided. Returns null on
  /// success or a message explaining why it was rejected.
  Future<String?> voidSale({required int saleId, String reason = ''}) async {
    final sale = await _dao.getSaleById(saleId);
    if (sale == null) return 'Sale not found';
    if (sale.status != 'ENDED') return 'Only completed sales can be voided';
    if (sale.voided) return 'This sale has already been voided';
    final state = SaleRefundState(sale, await _dao.getReturnsForSale(saleId));
    final returned = state.returnedQtyByLine;
    final quantities = <int, double>{};
    for (final line in sale.allLineItem) {
      final left = state.remainingQty(line, returned);
      if (left > 0) quantities[line.id] = left;
    }
    final amount = state.remainingAmount;
    if (quantities.isEmpty && amount <= 0.005) {
      return 'This sale has already been fully refunded';
    }
    return _commit(
      sale: sale,
      type: SaleReturn.typeVoid,
      quantities: quantities,
      amount: amount,
      reason: reason,
      markVoided: true,
    );
  }

  /// Refunds [quantities] (sale line id to quantity in line units). Passing
  /// every remaining unit gives back the rest of what was paid.
  Future<String?> refundItems({
    required int saleId,
    required Map<int, double> quantities,
    String reason = '',
  }) async {
    final sale = await _dao.getSaleById(saleId);
    if (sale == null) return 'Sale not found';
    if (sale.status != 'ENDED') return 'Only completed sales can be refunded';
    if (sale.voided) return 'This sale has already been voided';
    final state = SaleRefundState(sale, await _dao.getReturnsForSale(saleId));
    final returned = state.returnedQtyByLine;

    final selected = <int, double>{};
    for (final line in sale.allLineItem) {
      final qty = quantities[line.id] ?? 0.0;
      if (qty.isNaN || qty.isInfinite || qty <= 0) continue;
      final left = state.remainingQty(line, returned);
      if (qty > left + 1e-6) {
        return '${line.product.name}: only ${_qtyFor(line, left)} left to refund';
      }
      selected[line.id] = qty;
    }
    if (selected.isEmpty) return 'Select at least one item to refund';
    final amount = state.amountFor(selected);
    if (amount <= 0) return 'Nothing to refund';
    return _commit(
      sale: sale,
      type: SaleReturn.typeRefund,
      quantities: selected,
      amount: amount,
      reason: reason,
    );
  }

  String _qtyFor(LineItem line, double qty) {
    if (line.isPieceSale && line.product.piecesPerPack > 0) {
      return '${(qty * line.product.piecesPerPack).round()} pcs';
    }
    if (line.product.isPack) return '${formatQty(qty)} pk';
    return formatQty(qty);
  }

  Future<String?> _commit({
    required Sale sale,
    required String type,
    required Map<int, double> quantities,
    required double amount,
    required String reason,
    bool markVoided = false,
  }) async {
    final method = sale.paymentMethod;
    final customers = CustomerController.instance;
    final trimmedReason = reason.trim();

    // An utang reversal only works while the customer still owes enough.
    if (method == 'UTANG') {
      final charge = await customers.getChargeForSale(sale.id);
      if (charge == null) {
        return 'The utang charge for this sale was not found';
      }
      final balance = await customers.getBalance(charge.customerId);
      if (amount > balance + 0.005) {
        final customer = await customers.getCustomerById(charge.customerId);
        final name = customer?.name ?? 'The customer';
        return '$name only owes ${peso(balance)} now; cannot reverse ${peso(amount)}';
      }
    }

    final now = DateTimeStrategy.getCurrentTime();
    final returnId = await _dao.addReturn(
      saleId: sale.id,
      type: type,
      amount: amount,
      account: method,
      reason: trimmedReason,
      date: now,
    );
    if (returnId <= 0) return 'Could not save the return';

    // Split the amount over the selected lines by their share of the value.
    final lines = <(LineItem, double, double)>[];
    var rawTotal = 0.0;
    for (final line in sale.allLineItem) {
      final qty = quantities[line.id] ?? 0.0;
      if (qty <= 0) continue;
      final raw = line.quantity > 0
          ? line.totalPriceAtSale * (qty / line.quantity)
          : 0.0;
      rawTotal += raw;
      lines.add((line, qty, raw));
    }
    final items = <(LineItem, double, double)>[];
    var allocated = 0.0;
    for (final entry in lines) {
      final itemAmount = rawTotal > 0
          ? roundMoney(amount * entry.$3 / rawTotal)
          : 0.0;
      allocated = roundMoney(allocated + itemAmount);
      items.add((entry.$1, entry.$2, itemAmount));
    }
    // Put the rounding difference on the last line so the parts add up.
    if (items.isNotEmpty && (allocated - amount).abs() > 0.0001) {
      final last = items.removeLast();
      items.add((last.$1, last.$2, roundMoney(last.$3 + (amount - allocated))));
    }

    final stock = Inventory.instance.stock;
    for (final item in items) {
      await _dao.addReturnItem(
        returnId: returnId,
        saleId: sale.id,
        lineItemId: item.$1.id,
        productId: item.$1.product.id,
        quantity: item.$2,
        amount: item.$3,
        isPieceSale: item.$1.isPieceSale,
      );
      await stock.updateStockSum(item.$1.product.id, item.$2);
    }

    final capital = CapitalController.instance;
    if (method == 'GCASH') {
      await capital.setGcashBalance(await capital.getGcashBalance() - amount);
    } else if (method == 'UTANG') {
      final charge = await customers.getChargeForSale(sale.id);
      if (charge != null) {
        await customers.recordReturn(
          customerId: charge.customerId,
          saleId: sale.id,
          amount: amount,
          note: trimmedReason,
        );
      }
    } else {
      await capital.setStoreCash(await capital.getStoreCash() - amount);
    }

    if (markVoided) {
      await _dao.markSaleVoided(sale.id);
    }
    return null;
  }
}
