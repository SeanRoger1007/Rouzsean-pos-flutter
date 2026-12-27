import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/sale/sale.dart';
import '../../domain/sale/sale_ledger.dart';
import '../../domain/sale/sale_return.dart';
import '../../domain/sale/sale_return_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';
import 'receipt_preview_page.dart';

class _ReportRow {
  _ReportRow(
    this.id,
    this.qty,
    this.productNames,
    this.date,
    this.total,
    this.totalValue,
    this.paidValue,
    this.seller,
    this.status,
  );
  final int id;
  final String qty;
  final String productNames;
  final String date;

  /// Net amount shown in the table (after any voids / refunds).
  final String total;
  final double totalValue;

  /// Amount actually charged, passed to the receipt reprint.
  final double paidValue;
  final String seller;

  /// 'VOID', 'REFUNDED' or 'PARTIAL REFUND' for adjusted sales.
  final String? status;
}

/// Receipt history (port of `ReportFragment`): daily / weekly / monthly /
/// yearly sales table with search, totals and receipt reprint.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> with PosPageState {
  static const List<String> _periods = ['Daily', 'Weekly', 'Monthly', 'Yearly'];

  final TextEditingController _searchController = TextEditingController();

  int _period = 0;
  DateTime _currentTime = DateTimeStrategy.now();
  String _search = '';
  String _headerText = '';
  List<_ReportRow> _rows = [];
  double _total = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    await _update();
  }

  static DateTime _addMonthsClamped(DateTime d, int months) {
    var year = d.year;
    var month = d.month + months;
    while (month > 12) {
      month -= 12;
      year++;
    }
    while (month < 1) {
      month += 12;
      year--;
    }
    final lastDay = DateTime.utc(year, month + 1, 0).day;
    return DateTime.utc(
      year,
      month,
      d.day > lastDay ? lastDay : d.day,
      d.hour,
      d.minute,
      d.second,
    );
  }

  Future<void> _update() async {
    final token = beginLoad();
    final period = _period;
    final currentTime = _currentTime;
    final today = DateTimeStrategy.now();

    var cTime = currentTime;
    late DateTime eTime;
    late String headerText;

    if (period == 0) {
      final dateStr = DateTimeStrategy.getSQLDateFormat(currentTime);
      var label = dateStr;
      if (dateStr == DateTimeStrategy.getSQLDateFormat(today)) {
        label = 'TODAY';
      } else if (dateStr ==
          DateTimeStrategy.getSQLDateFormat(
            today.subtract(const Duration(days: 1)),
          )) {
        label = 'YESTERDAY';
      } else if (dateStr ==
          DateTimeStrategy.getSQLDateFormat(
            today.add(const Duration(days: 1)),
          )) {
        label = 'TOMORROW';
      }
      headerText = ' [$label ($dateStr)] ';
      eTime = currentTime;
    } else if (period == 1) {
      // Sunday-to-Saturday week (matches the dashboard's weekly range).
      while (cTime.weekday % 7 != 0) {
        cTime = cTime.subtract(const Duration(days: 1));
      }
      eTime = cTime.add(const Duration(days: 6));
      headerText =
          ' [${DateTimeStrategy.getSQLDateFormat(cTime)}] ~ [${DateTimeStrategy.getSQLDateFormat(eTime)}] ';
    } else if (period == 2) {
      cTime = DateTime.utc(currentTime.year, currentTime.month, 1);
      eTime = DateTime.utc(cTime.year, cTime.month + 1, 0);
      headerText = ' [${currentTime.year}-${currentTime.month}] ';
    } else {
      cTime = DateTime.utc(currentTime.year, 1, 1);
      eTime = DateTime.utc(
        cTime.year + 1,
        1,
        1,
      ).subtract(const Duration(days: 1));
      headerText = ' [${currentTime.year}] ';
    }

    final ledger = SaleLedger.instance;
    List<Sale> list;
    try {
      list = await ledger.getAllSaleDuring(cTime, eTime);
    } catch (e) {
      debugPrint('Report load failed: $e');
      list = [];
    }

    final query = _search.toLowerCase();
    final rows = <_ReportRow>[];
    var total = 0.0;

    for (final sale in list) {
      Sale? fullSale;
      try {
        fullSale = await ledger.getSaleById(sale.id);
      } catch (_) {}
      if (fullSale == null) continue;

      // Search filter: ID, seller or product name.
      var match = sale.id.toString().contains(query);
      if (!match) match = fullSale.sellerName.toLowerCase().contains(query);
      if (!match) {
        for (final item in fullSale.allLineItem) {
          if (item.product.name.toLowerCase().contains(query)) {
            match = true;
            break;
          }
        }
      }
      if (!match) continue;

      var returned = 0.0;
      try {
        final returns = await SaleReturnController.instance.getReturnsForSale(
          fullSale.id,
        );
        for (final entry in returns) {
          returned += entry.amount;
        }
      } catch (_) {}
      returned = roundMoney(returned);
      final net = fullSale.voided
          ? 0.0
          : math.max(0.0, roundMoney(fullSale.paidTotal - returned));
      String? status;
      if (fullSale.voided) {
        status = 'VOID';
      } else if (returned > 0.005) {
        status = net <= 0.005 ? 'REFUNDED' : 'PARTIAL REFUND';
      }

      final productNames = <String>[];
      var totalPacks = 0;
      var totalPieces = 0;
      var totalStandardQty = 0;
      var hasPacks = false;
      var hasStandard = false;
      for (final item in fullSale.allLineItem) {
        final p = item.product;
        productNames.add(p.name);
        if (p.isPack) {
          hasPacks = true;
          if (item.isPieceSale) {
            totalPieces += (item.quantity * p.piecesPerPack).round();
          } else {
            totalPacks += item.quantity.toInt();
          }
        } else {
          hasStandard = true;
          totalStandardQty += item.quantity.toInt();
        }
      }

      final quantitySummary = StringBuffer();
      if (hasPacks) {
        if (totalPacks > 0) quantitySummary.write('$totalPacks Pk');
        if (totalPieces > 0) {
          if (quantitySummary.isNotEmpty) quantitySummary.write(', ');
          quantitySummary.write('$totalPieces Pc');
        }
      }
      if (hasStandard) {
        if (quantitySummary.isNotEmpty) quantitySummary.write(', ');
        quantitySummary.write('$totalStandardQty');
      }

      rows.add(
        _ReportRow(
          fullSale.id,
          quantitySummary.isNotEmpty ? quantitySummary.toString() : '0',
          productNames.join(', '),
          fullSale.startTime ?? '',
          peso(net),
          net,
          fullSale.paidTotal,
          fullSale.sellerName,
          status,
        ),
      );
      total += net;
    }

    if (!isCurrent(token)) return;
    setState(() {
      _currentTime = cTime;
      _headerText = headerText;
      _rows = rows;
      _total = total;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(
        _currentTime.year,
        _currentTime.month,
        _currentTime.day,
      ),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    _currentTime = DateTime.utc(
      picked.year,
      picked.month,
      picked.day,
      _currentTime.hour,
      _currentTime.minute,
      _currentTime.second,
    );
    _update();
  }

  void _addDate(int increment) {
    final d = _currentTime;
    switch (_period) {
      case 0:
        _currentTime = d.add(Duration(days: increment));
      case 1:
        _currentTime = d.add(Duration(days: 7 * increment));
      case 2:
        _currentTime = _addMonthsClamped(d, increment);
      case 3:
        var year = d.year + increment;
        final lastDay = DateTime.utc(year, d.month + 1, 0).day;
        _currentTime = DateTime.utc(
          year,
          d.month,
          d.day > lastDay ? lastDay : d.day,
          d.hour,
          d.minute,
          d.second,
        );
    }
    _update();
  }

  void _openReceipt(_ReportRow row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReceiptPreviewPage(saleId: row.id, amountPaid: row.paidValue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final headerLabel = _headerText.trim();

    return Material(
      color: surface.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PosSegmented<int>(
              height: 42,
              fontSize: 12,
              gradient: AppGradients.brandSoft,
              items: [
                for (var i = 0; i < _periods.length; i++)
                  PosSegment<int>(
                    i,
                    _periods[i],
                    icon: switch (i) {
                      0 => Icons.today_rounded,
                      1 => Icons.date_range_rounded,
                      2 => Icons.calendar_month_rounded,
                      _ => Icons.event_rounded,
                    },
                  ),
              ],
              value: _period,
              onChanged: (value) {
                if (value == _period) return;
                setState(() => _period = value);
                _update();
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _navButton(
                  surface,
                  Icons.chevron_left_rounded,
                  () => _addDate(-1),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _pickDate,
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: surface.card,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: surface.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: AppColors.indigo,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                headerLabel,
                                style: TextStyle(
                                  color: surface.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _navButton(
                  surface,
                  Icons.chevron_right_rounded,
                  () => _addDate(1),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              onChanged: (value) {
                _search = value;
                setState(() {});
                _update();
              },
              style: TextStyle(color: surface.text, fontSize: 14),
              decoration: surface
                  .inputDecoration(
                    hint: 'Search ID, Product, or Seller...',
                    icon: Icons.search_rounded,
                    dense: true,
                  )
                  .copyWith(
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: surface.muted,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              _search = '';
                              setState(() {});
                              _update();
                            },
                          ),
                  ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: surface.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surface.border),
                  boxShadow: surface.shadow,
                ),
                child: Column(
                  children: [
                    _tableHeader(surface),
                    Expanded(
                      child: _rows.isEmpty
                          ? _emptyState(surface)
                          : ListView.separated(
                              itemCount: _rows.length,
                              separatorBuilder: (_, _) =>
                                  Divider(height: 1, color: surface.border),
                              itemBuilder: (context, index) =>
                                  _rowTile(surface, _rows[index], index),
                            ),
                    ),
                    _tableFooter(surface),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navButton(AppSurface surface, IconData icon, VoidCallback onTap) {
    return Material(
      color: surface.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: surface.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, color: surface.text, size: 22),
        ),
      ),
    );
  }

  Widget _emptyState(AppSurface surface) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_rounded, size: 48, color: surface.faint),
            const SizedBox(height: 10),
            Text(
              'No sales for this period',
              style: TextStyle(
                color: surface.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Completed sales will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: surface.muted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  static const List<(double, String)> _columns = [
    (0.9, 'ID'),
    (0.9, 'Qty'),
    (1.7, 'Product'),
    (1.9, 'Date'),
    (1.3, 'Total'),
    (1.1, 'Seller'),
    (1.2, 'Receipt'),
  ];

  Widget _tableHeader(AppSurface surface) {
    return Container(
      decoration: const BoxDecoration(gradient: AppGradients.brand),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            for (final cell in _columns)
              Expanded(
                flex: (cell.$1 * 10).round(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        cell.$2,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rowTile(AppSurface surface, _ReportRow row, int index) {
    final style = TextStyle(color: surface.text, fontSize: 10.5);
    final alt = index.isOdd ? surface.tint(AppColors.indigo, 0.035) : null;
    return Material(
      color: alt ?? Colors.transparent,
      child: InkWell(
        onTap: () => _openReceipt(row),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 9,
                child: Text(
                  '${row.id}',
                  textAlign: TextAlign.center,
                  style: style.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                flex: 9,
                child: Text(row.qty, textAlign: TextAlign.center, style: style),
              ),
              Expanded(
                flex: 17,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        row.productNames,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (row.status != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (row.status == 'VOID'
                                          ? AppColors.danger
                                          : AppColors.amber)
                                      .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              row.status!,
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: row.status == 'VOID'
                                    ? (surface.isDark
                                          ? const Color(0xFFF87171)
                                          : AppColors.danger)
                                    : (surface.isDark
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFFB45309)),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 19,
                child: Text(
                  row.date,
                  textAlign: TextAlign.center,
                  style: style.copyWith(color: surface.muted, fontSize: 9.5),
                ),
              ),
              Expanded(
                flex: 13,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    row.total,
                    textAlign: TextAlign.center,
                    style: style.copyWith(
                      fontWeight: FontWeight.w800,
                      color: row.status == 'VOID'
                          ? AppColors.danger
                          : surface.isDark
                          ? const Color(0xFFA5B4FC)
                          : AppColors.indigo,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 11,
                child: Text(
                  row.seller,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              Expanded(
                flex: 12,
                child: Center(
                  child: IconBadge(
                    icon: Icons.receipt_long_rounded,
                    color: AppColors.indigo,
                    size: 28,
                    radius: 9,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tableFooter(AppSurface surface) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(gradient: AppGradients.brand),
      child: Row(
        children: [
          const Expanded(
            flex: 6,
            child: Padding(
              padding: EdgeInsets.only(left: 14),
              child: Text(
                'Total',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  peso(_total),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
