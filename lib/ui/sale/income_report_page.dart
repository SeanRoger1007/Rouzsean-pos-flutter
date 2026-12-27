import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/loading/loading_controller.dart';
import '../../domain/sale/sale_ledger.dart';
import '../../domain/sale/sale_return_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';

class _SaleItem {
  _SaleItem(
    this.seller,
    this.product,
    this.qty,
    this.cost,
    this.price,
    this.dateTime,
  );
  final String seller;
  final String product;
  final String qty;
  final double cost;
  final double price;
  final String dateTime;
}

class _IncomeItem {
  _IncomeItem(this.description, this.dateTime, this.amount, this.note);
  final String description;
  final String dateTime;
  final double amount;
  final String note;
}

class _LoadingProfitItem {
  _LoadingProfitItem(
    this.category,
    this.subCategory,
    this.dateTime,
    this.amount,
  );
  final String category;
  final String subCategory;
  final String dateTime;
  final double amount;
}

/// Port of `IncomeReportActivity`: sales, other finance income and loading
/// profits for a date range, with total income and total profit.
class IncomeReportPage extends StatefulWidget {
  const IncomeReportPage({super.key, required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  @override
  State<IncomeReportPage> createState() => _IncomeReportPageState();
}

class _IncomeReportPageState extends State<IncomeReportPage> {
  final List<_SaleItem> _saleItems = [];
  final List<_IncomeItem> _financeItems = [];
  final List<_LoadingProfitItem> _loadingItems = [];
  double _grandTotal = 0;
  double _grandProfit = 0;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _qtyText(double qty) =>
      qty == qty.truncateToDouble() ? qty.toInt().toString() : qty.toString();

  Future<void> _load() async {
    final saleItems = <_SaleItem>[];
    final financeItems = <_IncomeItem>[];
    final loadingItems = <_LoadingProfitItem>[];
    var grandTotal = 0.0;
    var grandProfit = 0.0;

    final startStr = DateTimeStrategy.getSQLDateFormat(widget.start);
    final endStr = DateTimeStrategy.getSQLDateFormat(widget.end);

    // 1. Sales
    try {
      final inventory = Inventory.instance;
      final sales = await SaleLedger.instance.getAllSaleDuring(
        widget.start,
        widget.end,
      );

      final productCosts = <int, double>{};
      for (final p in await inventory.productCatalog.getAllProduct()) {
        final lots = await inventory.stock.getProductLotByProductId(p.id);
        productCosts[p.id] = lots.isNotEmpty ? lots.last.unitCost : 0.0;
      }

      for (final s in sales) {
        final fullSale = await SaleLedger.instance.getSaleById(s.id);
        if (fullSale == null || fullSale.voided) continue;
        final seller = fullSale.sellerName;
        // A discount is shared over the lines by value so the sales income
        // adds up to what was actually charged.
        final factor = fullSale.total > 0
            ? fullSale.paidTotal / fullSale.total
            : 1.0;
        for (final item in fullSale.allLineItem) {
          final unitCost = productCosts[item.product.id] ?? 0.0;
          final totalCost = unitCost * item.quantity;
          final revenue = item.totalPriceAtSale * factor;

          final String qtyStr;
          if (item.product.isPack) {
            if (item.isPieceSale) {
              final pieces = (item.quantity * item.product.piecesPerPack)
                  .round();
              qtyStr = '$pieces pcs';
            } else {
              qtyStr = '${_qtyText(item.quantity)} pk';
            }
          } else {
            qtyStr = _qtyText(item.quantity);
          }

          saleItems.add(
            _SaleItem(
              seller,
              item.product.name,
              qtyStr,
              totalCost,
              revenue,
              fullSale.endTime ?? '',
            ),
          );
          grandTotal += revenue;
          grandProfit += revenue - totalCost;
        }
      }

      // Voids and refunds recorded in this period reduce the sales income.
      final returns = await SaleReturnController.instance.getReturnsDuring(
        widget.start,
        widget.end,
      );
      for (final r in returns) {
        final label = r.isVoid ? 'Void' : 'Refund';
        for (final item in r.items) {
          final product = await inventory.productCatalog.getProductById(
            item.productId,
          );
          final unitCost = productCosts[item.productId] ?? 0.0;
          final totalCost = unitCost * item.quantity;
          final String qtyStr;
          if (product != null && product.isPack) {
            if (item.isPieceSale) {
              final pieces = (item.quantity * product.piecesPerPack).round();
              qtyStr = '-$pieces pcs';
            } else {
              qtyStr = '-${_qtyText(item.quantity)} pk';
            }
          } else {
            qtyStr = '-${_qtyText(item.quantity)}';
          }
          saleItems.add(
            _SaleItem(
              label,
              product?.name ?? 'Item #${item.productId}',
              qtyStr,
              -totalCost,
              -item.amount,
              r.date,
            ),
          );
          grandTotal -= item.amount;
          grandProfit -= item.amount - totalCost;
        }
      }
    } catch (_) {}

    // 2. Finance income transactions
    final transactions = await FinanceController.instance
        .getTransactionsBetween('INCOME', startStr, endStr);
    for (final t in transactions) {
      financeItems.add(_IncomeItem(t.categoryName, t.date, t.amount, t.notes));
      grandTotal += t.amount;
      grandProfit += t.amount;
    }

    // 3. Loading profits
    try {
      final loading = LoadingController.instance;
      final loadingSales = await loading.getLoadingProfits(startStr, endStr);
      final cats = await loading.getAllCategories();
      for (final t in loadingSales) {
        var catName = 'Unknown';
        for (final c in cats) {
          if (c.id == t.categoryId) {
            catName = c.name;
            break;
          }
        }
        var subName = 'Custom Load';
        if (t.subCategoryId != -1) {
          final subs = await loading.getSubCategories(t.categoryId);
          for (final s in subs) {
            if (s.id == t.subCategoryId) {
              subName = s.name;
              break;
            }
          }
        }
        loadingItems.add(
          _LoadingProfitItem(catName, subName, t.date, t.amountSold),
        );
        grandTotal += t.amountSold;
        grandProfit += t.amountSold - t.amountDeducted;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _saleItems
        ..clear()
        ..addAll(saleItems);
      _financeItems
        ..clear()
        ..addAll(financeItems);
      _loadingItems
        ..clear()
        ..addAll(loadingItems);
      _grandTotal = grandTotal;
      _grandProfit = grandProfit;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final primary = surface.text;
    final muted = surface.muted;
    final accent = surface.isDark ? const Color(0xFF4ADE80) : AppColors.success;
    final money = surface.isDark ? const Color(0xFF4ADE80) : AppColors.success;

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: const PosBackBar(
        title: 'Income Report',
        backgroundColor: AppColors.success,
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ReportSectionLabel(
                    'STORE SALES',
                    color: accent,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (0.6, 'Seller', TextAlign.left),
                      (1.2, 'Product', TextAlign.left),
                      (0.4, 'Qty', TextAlign.center),
                      (0.7, 'Date & Time', TextAlign.center),
                      (0.5, 'Cost', TextAlign.right),
                      (0.5, 'Sale', TextAlign.right),
                    ],
                  ),
                  _withDividers(
                    _saleItems,
                    (s) => _saleRow(s, primary, muted, money),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'OTHER INCOME (FINANCE)',
                    color: accent,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.3, 'Description', TextAlign.left),
                      (0.8, 'Date & Time', TextAlign.center),
                      (0.3, 'Amount', TextAlign.right),
                      (0.03, ' ', TextAlign.left),
                    ],
                  ),
                  _withDividers(
                    _financeItems,
                    (i) => _incomeRow(i, primary, muted, money),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'LOADING PROFITS',
                    color: accent,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (0.8, 'Category', TextAlign.left),
                      (1.0, 'Sub-Category', TextAlign.left),
                      (1.0, 'Date & Time', TextAlign.center),
                      (0.6, 'Amount', TextAlign.right),
                    ],
                  ),
                  _withDividers(
                    _loadingItems,
                    (l) => _loadingRow(l, primary),
                    surface.border,
                    muted,
                  ),
                  Container(
                    margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppGradients.green,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.success.withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 7),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'TOTAL INCOME',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            Text(
                              peso(_grandTotal),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Divider(height: 1, color: Colors.white24),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'TOTAL PROFITS',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            Text(
                              peso(_grandProfit),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _withDividers<T>(
    List<T> items,
    Widget Function(T) builder,
    Color dividerColor,
    Color muted,
  ) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'No records',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 12),
        ),
      );
    }
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      children.add(builder(items[i]));
      if (i < items.length - 1) {
        children.add(Container(height: 1, color: dividerColor));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _expanded(int weight10, Widget child) =>
      Expanded(flex: weight10, child: child);

  Widget _saleRow(_SaleItem item, Color primary, Color muted, Color money) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _expanded(
            6,
            Text(item.seller, style: TextStyle(color: primary, fontSize: 10)),
          ),
          _expanded(
            12,
            Text(
              item.product,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 10),
            ),
          ),
          _expanded(
            4,
            Text(
              item.qty,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 10),
            ),
          ),
          _expanded(
            7,
            Text(
              item.dateTime,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 9),
            ),
          ),
          _expanded(
            5,
            Text(
              peso(item.cost),
              textAlign: TextAlign.right,
              style: TextStyle(color: muted, fontSize: 10),
            ),
          ),
          _expanded(
            5,
            Text(
              peso(item.price),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: item.price < 0 ? AppColors.danger : money,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _incomeRow(_IncomeItem item, Color primary, Color muted, Color money) {
    final hasNote = item.note.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          _expanded(
            13,
            Text(
              item.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 13),
            ),
          ),
          _expanded(
            8,
            Text(
              item.dateTime,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ),
          Text(
            peso(item.amount),
            style: TextStyle(
              color: money,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (hasNote)
            GestureDetector(
              onTap: () => showMessageDialog(
                context,
                title: 'Note',
                message: item.note,
                buttonLabel: 'Close',
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.info_outline, size: 24, color: primary),
              ),
            )
          else
            const SizedBox(width: 32),
        ],
      ),
    );
  }

  Widget _loadingRow(_LoadingProfitItem item, Color primary) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _expanded(
            8,
            Text(
              item.category,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 12),
            ),
          ),
          _expanded(
            10,
            Text(
              item.subCategory,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 12),
            ),
          ),
          _expanded(
            10,
            Text(
              item.dateTime,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 12),
            ),
          ),
          _expanded(
            6,
            Text(
              peso(item.amount),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: primary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
