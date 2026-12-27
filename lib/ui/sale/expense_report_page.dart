import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/stock_adjustment.dart';
import '../../domain/inventory/stock_adjustment_controller.dart';
import '../../domain/loading/loading_controller.dart';
import '../../domain/staff/staff_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';

class _StaffItem {
  _StaffItem(this.name, this.hrs, this.date, this.amount);
  final String name;
  final double hrs;
  final String date;
  final double amount;
}

class _ExpenseItem {
  _ExpenseItem(
    this.name,
    this.qty,
    this.date,
    this.amount, [
    this.note = '',
    this.hasNote = false,
  ]);
  final String name;
  final String qty;
  final String date;
  final double amount;
  final String note;
  final bool hasNote;
}

class _LoadingRestockItem {
  _LoadingRestockItem(this.category, this.dateTime, this.amount);
  final String category;
  final String dateTime;
  final double amount;
}

/// Port of `ExpenseReportActivity`: staff salaries, inventory restocks,
/// owner use/withdrawals, other finance expenses and loading restocks.
class ExpenseReportPage extends StatefulWidget {
  const ExpenseReportPage({super.key, required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  @override
  State<ExpenseReportPage> createState() => _ExpenseReportPageState();
}

class _ExpenseReportPageState extends State<ExpenseReportPage> {
  final List<_StaffItem> _staffItems = [];
  final List<_ExpenseItem> _restockItems = [];
  final List<_ExpenseItem> _writeOffItems = [];
  final List<_ExpenseItem> _ownerItems = [];
  final List<_ExpenseItem> _financeItems = [];
  final List<_LoadingRestockItem> _loadingRestockItems = [];
  double _grandTotal = 0;
  double _ownerTotal = 0;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final staffItems = <_StaffItem>[];
    final restockItems = <_ExpenseItem>[];
    final writeOffItems = <_ExpenseItem>[];
    final ownerItems = <_ExpenseItem>[];
    final financeItems = <_ExpenseItem>[];
    final loadingRestockItems = <_LoadingRestockItem>[];
    var grandTotal = 0.0;
    var ownerTotal = 0.0;

    final startStr = DateTimeStrategy.getSQLDateFormat(widget.start);
    final endStr = DateTimeStrategy.getSQLDateFormat(widget.end);

    // 1. Staff salaries
    final staffController = StaffController.instance;
    final logs = await staffController.getWorkLogsBetween(startStr, endStr);
    final staffList = await staffController.getAllStaff();
    for (final log in logs) {
      for (final s in staffList) {
        if (s.id == log.staffId) {
          final divisor = s.defaultHours > 0 ? s.defaultHours : 12.0;
          final amount = (s.dailySalary / divisor) * log.hoursWorked;
          staffItems.add(_StaffItem(s.name, log.hoursWorked, log.date, amount));
          grandTotal += amount;
          break;
        }
      }
    }

    // 2. Product lots (restock)
    try {
      final lots = await Inventory.instance.stock.getAllProductLotDuring(
        widget.start,
        widget.end,
      );
      for (final lot in lots) {
        final amount = lot.unitCost * lot.quantity;
        restockItems.add(
          _ExpenseItem(
            lot.product.name,
            lot.quantity.toInt().toString(),
            lot.dateAdded,
            amount,
          ),
        );
        grandTotal += amount;
      }
    } catch (_) {}

    // 2b. Stock write-offs (damaged, expired, lost)
    try {
      final adjustments = await StockAdjustmentController.instance
          .getAdjustmentsDuring(widget.start, widget.end);
      final products = await Inventory.instance.productCatalog.getAllProduct();
      final byId = {for (final p in products) p.id: p};
      for (final a in adjustments) {
        if (!a.isRemoval) continue;
        final product = byId[a.productId];
        final name = product?.name ?? 'Product #${a.productId}';
        writeOffItems.add(
          _ExpenseItem(
            '$name (${StockAdjustment.reasonLabel(a.reason)})',
            product != null
                ? StockAdjustmentController.quantityLabel(product, a.quantity)
                : formatQty(a.quantity),
            a.date,
            a.totalCost,
            a.note,
            a.note.isNotEmpty,
          ),
        );
        grandTotal += a.totalCost;
      }
    } catch (_) {}

    // 3. Finance transactions
    final transactions = await FinanceController.instance
        .getTransactionsBetween('EXPENSE', startStr, endStr);
    for (final t in transactions) {
      final catName = t.categoryName;
      if (catName.toLowerCase() == 'owner_use') {
        final note = t.notes;
        var desc = note.isNotEmpty ? note : 'Owner Use';
        var qtyStr = '0';
        if (note.contains('|')) {
          final parts = note.split('|');
          if (parts.length > 1) desc = parts[1].trim();
          final meta = parts[0].trim();
          if (meta.contains('[PRODUCT_USE]')) {
            final lastOpen = meta.lastIndexOf('[');
            final lastClose = meta.lastIndexOf(']');
            if (lastOpen >= 0 && lastClose > lastOpen) {
              qtyStr = meta.substring(lastOpen + 1, lastClose);
            }
          } else if (meta.contains('[MONEY_USE]') ||
              meta.contains('[LOADING_USE]')) {
            qtyStr = '-';
          }
        }
        ownerItems.add(_ExpenseItem(desc, qtyStr, t.date, t.amount));
        ownerTotal += t.amount;
      } else if (catName.toLowerCase() != 'inventory') {
        // "Inventory" is skipped to avoid double counting with the restock section.
        financeItems.add(
          _ExpenseItem(catName, '', t.date, t.amount, t.notes, true),
        );
        grandTotal += t.amount;
      }
    }

    // 4. Loading restocks
    try {
      final loading = LoadingController.instance;
      final loadingRestocks = await loading.getLoadingRestocks(
        startStr,
        endStr,
      );
      final cats = await loading.getAllCategories();
      for (final t in loadingRestocks) {
        var catName = 'Unknown';
        for (final c in cats) {
          if (c.id == t.categoryId) {
            catName = c.name;
            break;
          }
        }
        loadingRestockItems.add(
          _LoadingRestockItem(catName, t.date, t.amountPaid),
        );
        grandTotal += t.amountPaid;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _staffItems
        ..clear()
        ..addAll(staffItems);
      _restockItems
        ..clear()
        ..addAll(restockItems);
      _writeOffItems
        ..clear()
        ..addAll(writeOffItems);
      _ownerItems
        ..clear()
        ..addAll(ownerItems);
      _financeItems
        ..clear()
        ..addAll(financeItems);
      _loadingRestockItems
        ..clear()
        ..addAll(loadingRestockItems);
      _grandTotal = grandTotal;
      _ownerTotal = ownerTotal;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final primary = surface.text;
    final muted = surface.muted;
    final danger = surface.isDark ? const Color(0xFFF87171) : AppColors.danger;
    final pink = surface.isDark ? const Color(0xFFF472B6) : AppColors.pink;
    final purple = surface.isDark
        ? const Color(0xFFC084FC)
        : const Color(0xFF9C27B0);

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: const PosBackBar(
        title: 'Expense Report',
        backgroundColor: AppColors.danger,
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ReportSectionLabel(
                    'STAFF WORK LOGS (SALARY)',
                    color: pink,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.2, 'Name', TextAlign.left),
                      (0.6, 'Hrs', TextAlign.center),
                      (0.8, 'Date', TextAlign.center),
                      (0.8, 'Amount', TextAlign.right),
                    ],
                  ),
                  _withDividers(
                    _staffItems,
                    (s) => _staffRow(s, primary, muted, pink),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'INVENTORY RESTOCK',
                    color: danger,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.3, 'Product', TextAlign.left),
                      (0.4, 'Qty', TextAlign.center),
                      (0.8, 'Date', TextAlign.center),
                      (0.3, 'Amount', TextAlign.right),
                      (0.03, ' ', TextAlign.left),
                    ],
                  ),
                  _withDividers(
                    _restockItems,
                    (r) => _expenseRow(r, primary, muted, danger),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'STOCK WRITE-OFFS',
                    color: danger,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.3, 'Product', TextAlign.left),
                      (0.4, 'Qty', TextAlign.center),
                      (0.8, 'Date', TextAlign.center),
                      (0.3, 'Amount', TextAlign.right),
                      (0.03, ' ', TextAlign.left),
                    ],
                  ),
                  _withDividers(
                    _writeOffItems,
                    (w) => _expenseRow(w, primary, muted, danger),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'ROUZSEAN USE (PRODUCT/MONEY)',
                    color: purple,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.3, 'Description', TextAlign.left),
                      (0.4, 'Qty', TextAlign.center),
                      (0.8, 'Date', TextAlign.center),
                      (0.3, 'Amount', TextAlign.right),
                      (0.03, ' ', TextAlign.left),
                    ],
                  ),
                  _withDividers(
                    _ownerItems,
                    (o) => _expenseRow(o, primary, muted, danger),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'OTHER EXPENSES (FINANCE)',
                    color: danger,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.3, 'Category', TextAlign.left),
                      (0.8, 'Date', TextAlign.center),
                      (0.3, 'Amount', TextAlign.right),
                      (0.03, ' ', TextAlign.left),
                    ],
                  ),
                  _withDividers(
                    _financeItems,
                    (f) =>
                        _expenseRow(f, primary, muted, danger, showQty: false),
                    surface.border,
                    muted,
                  ),
                  ReportSectionLabel(
                    'LOADING RESTOCKS',
                    color: danger,
                    background: surface.bg,
                  ),
                  ReportColumnHeader(
                    background: surface.field,
                    textColor: muted,
                    cells: const [
                      (1.0, 'Category', TextAlign.left),
                      (1.0, 'Date', TextAlign.center),
                      (0.8, 'Amount', TextAlign.right),
                    ],
                  ),
                  _withDividers(
                    _loadingRestockItems,
                    (l) => _loadingRestockRow(l, primary, danger),
                    surface.border,
                    muted,
                  ),
                  Container(
                    margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppGradients.red,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.danger.withValues(alpha: 0.3),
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
                                'TOTAL BUSINESS EXPENSE',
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
                                fontSize: 18,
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
                                'TOTAL OWNER WITHDRAWAL/USE',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            Text(
                              peso(_ownerTotal),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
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

  Widget _staffRow(_StaffItem item, Color primary, Color muted, Color pink) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          _expanded(
            12,
            Text(
              item.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 13),
            ),
          ),
          _expanded(
            6,
            Text(
              formatHours(item.hrs),
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ),
          _expanded(
            8,
            Text(
              item.date,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ),
          _expanded(
            8,
            Text(
              peso(item.amount),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: pink,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expenseRow(
    _ExpenseItem item,
    Color primary,
    Color muted,
    Color danger, {
    bool showQty = true,
  }) {
    final showNoteIcon = item.hasNote && item.note.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          _expanded(
            13,
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primary, fontSize: 13),
            ),
          ),
          if (showQty)
            _expanded(
              4,
              Text(
                item.qty,
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          _expanded(
            8,
            Text(
              item.date,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ),
          Text(
            peso(item.amount),
            style: TextStyle(
              color: danger,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (item.hasNote)
            if (showNoteIcon)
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
              const SizedBox(width: 32)
          else
            const SizedBox(width: 32),
        ],
      ),
    );
  }

  Widget _loadingRestockRow(
    _LoadingRestockItem item,
    Color primary,
    Color danger,
  ) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _expanded(
            10,
            Text(
              item.category,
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
            8,
            Text(
              peso(item.amount),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: danger,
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
