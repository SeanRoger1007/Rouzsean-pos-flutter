import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/capital/capital_controller.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/stock_adjustment_controller.dart';
import '../../domain/loading/loading_controller.dart';
import '../../domain/sale/sale.dart';
import '../../domain/sale/sale_ledger.dart';
import '../../domain/sale/sale_return_controller.dart';
import '../../domain/staff/staff_controller.dart';
import '../sale/expense_report_page.dart';
import '../sale/income_report_page.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';

/// Dashboard (port of `HomeFragment`): always-dark command centre with a
/// sales trend chart, period switcher, date navigation and KPI cards.
class StoreOverviewPage extends StatefulWidget {
  const StoreOverviewPage({super.key});

  @override
  State<StoreOverviewPage> createState() => _StoreOverviewPageState();
}

enum _Period { daily, weekly, monthly }

class _StoreOverviewPageState extends State<StoreOverviewPage>
    with PosPageState {
  _Period _period = _Period.daily;
  late DateTime _selectedDate;
  Timer? _clockTimer;
  String _clockText = '';

  double _totalIncome = 0;
  double _totalProfit = 0;
  double _cashRevenue = 0;
  double _gcashRevenue = 0;
  double _utangRevenue = 0;
  double _totalExpenses = 0;
  double _stockValue = 0;
  double _storeCash = 0;
  double _gcashBalance = 0;
  String _staffOnDuty = 'None';
  List<Sale> _chartSales = [];
  int? _selectedSaleIndex;

  static const Color _bgDark = Color(0xFF0B0C10);
  static const Color _text = Color(0xFFF8FAFC);
  static const Color _muted = Color(0xFF94A3B8);

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTimeStrategy.now();
    _clockText = DateTimeStrategy.clock(DateTime.now());
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _clockText = DateTimeStrategy.clock(DateTime.now()));
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    await _loadData(token);
  }

  DateTime get _rangeStart {
    final d = _selectedDate;
    switch (_period) {
      case _Period.daily:
        return DateTime.utc(d.year, d.month, d.day);
      case _Period.weekly:
        final start = d.subtract(Duration(days: d.weekday % 7));
        return DateTime.utc(start.year, start.month, start.day);
      case _Period.monthly:
        return DateTime.utc(d.year, d.month, 1);
    }
  }

  DateTime get _rangeEnd {
    final d = _selectedDate;
    switch (_period) {
      case _Period.daily:
        return DateTime.utc(d.year, d.month, d.day, 23, 59, 59);
      case _Period.weekly:
        final start = _rangeStart;
        final end = start.add(const Duration(days: 6));
        return DateTime.utc(end.year, end.month, end.day, 23, 59, 59);
      case _Period.monthly:
        return DateTime.utc(d.year, d.month + 1, 0, 23, 59, 59);
    }
  }

  String get _dateLabel {
    final start = _rangeStart;
    final end = _rangeEnd;
    switch (_period) {
      case _Period.daily:
        final sqlDate = DateTimeStrategy.getSQLDateFormat(start);
        final now = DateTimeStrategy.now();
        final todayStr = DateTimeStrategy.getSQLDateFormat(now);
        final yesterdayStr = DateTimeStrategy.getSQLDateFormat(
          now.subtract(const Duration(days: 1)),
        );
        final tomorrowStr = DateTimeStrategy.getSQLDateFormat(
          now.add(const Duration(days: 1)),
        );
        if (sqlDate == todayStr) return 'TODAY ($sqlDate)';
        if (sqlDate == yesterdayStr) return 'YESTERDAY ($sqlDate)';
        if (sqlDate == tomorrowStr) return 'TOMORROW ($sqlDate)';
        return sqlDate;
      case _Period.weekly:
        return '${DateTimeStrategy.getSQLDateFormat(start)} ~ ${DateTimeStrategy.getSQLDateFormat(end)}';
      case _Period.monthly:
        return '${start.year}-${start.month}';
    }
  }

  Future<void> _loadData(int token) async {
    final start = _rangeStart;
    final end = _rangeEnd;
    try {
      final saleLedger = SaleLedger.instance;
      final inventory = Inventory.instance;

      final summary = await saleLedger.getSaleSummaryDuring(start, end);
      final quickSales = await saleLedger.getAllSaleDuring(start, end);
      final totalRevenue = summary.totalRevenue;
      final totalCogs = summary.totalCost;

      var cashRevenue = 0.0;
      var gcashRevenue = 0.0;
      var utangRevenue = 0.0;
      for (final s in quickSales) {
        if (s.paymentMethod == 'GCASH') {
          gcashRevenue += s.paidTotal;
        } else if (s.paymentMethod == 'UTANG') {
          utangRevenue += s.paidTotal;
        } else {
          cashRevenue += s.paidTotal;
        }
      }
      // Voids and refunds made in this period lower the matching account.
      try {
        final returns = await SaleReturnController.instance.getReturnsDuring(
          start,
          end,
        );
        for (final r in returns) {
          if (r.account == 'GCASH') {
            gcashRevenue -= r.amount;
          } else if (r.account == 'UTANG') {
            utangRevenue -= r.amount;
          } else {
            cashRevenue -= r.amount;
          }
        }
      } catch (_) {}

      // Restocking costs from product lots purchased in this period.
      final lots = await inventory.stock.getAllProductLotDuring(start, end);
      var restockingExpenses = 0.0;
      for (final lot in lots) {
        restockingExpenses += lot.unitCost * lot.quantity;
      }

      final startStr = DateTimeStrategy.getSQLDateFormat(start);
      final endStr = DateTimeStrategy.getSQLDateFormat(end);
      final staffExpenses = await StaffController.instance
          .getTotalSalaryBetween(startStr, endStr);

      // Other expenses (utilities, etc.), excluding owner use.
      var otherExpenses = 0.0;
      final transactions = await FinanceController.instance
          .getTransactionsBetween('EXPENSE', startStr, endStr);
      for (final t in transactions) {
        if (t.categoryName.toLowerCase() != 'owner_use') {
          otherExpenses += t.amount;
        }
      }
      // Stock write-offs (damaged, expired, lost) cost the average purchase
      // cost of the items removed.
      var writeOffCost = 0.0;
      try {
        final adjustments = await StockAdjustmentController.instance
            .getAdjustmentsDuring(start, end);
        for (final a in adjustments) {
          if (a.isRemoval) writeOffCost += a.totalCost;
        }
      } catch (_) {}
      final totalExpenses =
          restockingExpenses + staffExpenses + otherExpenses + writeOffCost;

      // Loading revenue / markup.
      var loadingRevenue = 0.0;
      var loadingMarkup = 0.0;
      try {
        final loadingSales = await LoadingController.instance.getLoadingProfits(
          startStr,
          endStr,
        );
        for (final t in loadingSales) {
          loadingRevenue += t.amountSold;
          loadingMarkup += (t.amountSold - t.amountDeducted);
          if (t.paymentMethod == 'GCASH') {
            gcashRevenue += t.amountSold;
          } else {
            cashRevenue += t.amountSold;
          }
        }
      } catch (_) {}

      final totalMarkupProfit =
          (totalRevenue - totalCogs - writeOffCost) + loadingMarkup;
      final totalIncome = totalRevenue + loadingRevenue;

      // Full sales (with line items) for the chart; voided sales are left out.
      final fullSales = <Sale>[];
      for (final s in quickSales) {
        if (s.voided) continue;
        final full = await saleLedger.getSaleById(s.id);
        if (full != null) fullSales.add(full);
      }

      // Current stock value at retail price.
      var stockValue = 0.0;
      final allProducts = await inventory.productCatalog.getAllProduct();
      for (final p in allProducts) {
        final currentStock = await inventory.stock.getStockSumDoubleById(p.id);
        stockValue += p.unitPrice * currentStock;
      }

      final storeCash = await CapitalController.instance.getStoreCash();
      final gcashBalance = await CapitalController.instance.getGcashBalance();
      final staffNames = await StaffController.instance.getStaffNamesWorkedOn(
        DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
      );

      if (!isCurrent(token)) return;
      setState(() {
        _cashRevenue = cashRevenue;
        _gcashRevenue = gcashRevenue;
        _utangRevenue = utangRevenue;
        _totalProfit = totalMarkupProfit;
        _totalIncome = totalIncome;
        _totalExpenses = totalExpenses;
        _stockValue = stockValue;
        _storeCash = storeCash;
        _gcashBalance = gcashBalance;
        _staffOnDuty = staffNames;
        _chartSales = fullSales;
        _selectedSaleIndex = null;
      });
    } catch (e) {
      debugPrint('StoreOverview load failed: $e');
    }
  }

  void _setPeriod(_Period period) {
    if (_period == period) return;
    setState(() => _period = period);
    _selectedSaleIndex = null;
    reload();
  }

  void _addDate(int amount) {
    final d = _selectedDate;
    switch (_period) {
      case _Period.daily:
        _selectedDate = d.add(Duration(days: amount));
      case _Period.weekly:
        _selectedDate = d.add(Duration(days: 7 * amount));
      case _Period.monthly:
        var year = d.year;
        var month = d.month + amount;
        while (month > 12) {
          month -= 12;
          year++;
        }
        while (month < 1) {
          month += 12;
          year--;
        }
        final lastDay = DateTime.utc(year, month + 1, 0).day;
        _selectedDate = DateTime.utc(
          year,
          month,
          d.day > lastDay ? lastDay : d.day,
        );
    }
    _selectedSaleIndex = null;
    reload();
  }

  Future<void> _showDatePicker() async {
    final initial = DateTime(
      _rangeStart.year,
      _rangeStart.month,
      _rangeStart.day,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _selectedDate = DateTimeStrategy.calendarDate(
        picked.year,
        picked.month,
        picked.day,
      );
      _selectedSaleIndex = null;
    });
    reload();
  }

  Future<void> _showEditCapitalDialog(String key) async {
    final isCash = key == 'store_cash';
    final current = isCash
        ? await CapitalController.instance.getStoreCash()
        : await CapitalController.instance.getGcashBalance();
    if (!mounted) return;
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _EditCapitalDialog(isCash: isCash, initial: current),
    );
    if (value == null || !mounted) return;
    if (isCash) {
      await CapitalController.instance.setStoreCash(value);
    } else {
      await CapitalController.instance.setGcashBalance(value);
    }
    if (mounted) app.refreshAll();
  }

  void _openIncomeReport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncomeReportPage(start: _rangeStart, end: _rangeEnd),
      ),
    );
  }

  void _openExpenseReport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExpenseReportPage(start: _rangeStart, end: _rangeEnd),
      ),
    );
  }

  String get _chartDetailText {
    if (_chartSales.isEmpty) return 'No sales data for this period.';
    final index = _selectedSaleIndex;
    if (index == null || index < 0 || index >= _chartSales.length) {
      return 'Drag across to see details (X: Sales, Y: Revenue)';
    }
    final sale = _chartSales[index];
    final items = sale.allLineItem;
    final detail = <String>[];
    for (final item in items) {
      detail.add(
        '${item.product.name} (${formatQty(item.quantity)}x) @ ${peso(item.totalPriceAtSale)}',
      );
    }
    final method = sale.paymentMethod;
    final timeAmPm = DateTimeStrategy.formatToAmPm(sale.startTime ?? '');
    return '${detail.join(' | ')}\n$method • $timeAmPm';
  }

  @override
  Widget build(BuildContext context) {
    final chartDetail = _chartDetailText;
    final hasSelection =
        _chartSales.isNotEmpty &&
        _selectedSaleIndex != null &&
        _selectedSaleIndex! >= 0 &&
        _selectedSaleIndex! < _chartSales.length;

    return Container(
      color: _bgDark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            AppAssets.backgroundLogo,
            fit: BoxFit.cover,
            opacity: const AlwaysStoppedAnimation(0.22),
          ),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xE60B0C10),
                  Color(0xCC101018),
                  Color(0xF20B0C10),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Store Overview',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Business at a glance',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: AppColors.gold,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _clockText,
                            style: const TextStyle(
                              color: Color(0xFFE2E8F0),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCols = constraints.maxWidth >= 620;
                        final halfWidth = twoCols
                            ? (constraints.maxWidth - 10) / 2
                            : constraints.maxWidth;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _chartCard(chartDetail, hasSelection),
                            const SizedBox(height: 12),
                            _revenueCard(),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                SizedBox(
                                  width: halfWidth,
                                  child: _expensesCard(),
                                ),
                                SizedBox(
                                  width: halfWidth,
                                  child: _stockValueCard(),
                                ),
                                SizedBox(width: halfWidth, child: _cashCard()),
                                SizedBox(width: halfWidth, child: _gcashCard()),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _staffCard(),
                            const SizedBox(height: 28),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartCard(String chartDetail, bool hasSelection) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF191A22), Color(0xFF101117)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x40D4AF37)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 300;
              const title = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sales Trend',
                    style: TextStyle(
                      color: _text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 1),
                  Text(
                    'Revenue per transaction',
                    style: TextStyle(color: _muted, fontSize: 10.5),
                  ),
                ],
              );
              final segment = PosSegmented<_Period>(
                height: 34,
                fontSize: 9.5,
                color: AppColors.violet,
                gradient: AppGradients.brandSoft,
                trackColor: Colors.white.withValues(alpha: 0.06),
                borderColor: Colors.white.withValues(alpha: 0.1),
                unselectedColor: const Color(0xFF94A3B8),
                items: const [
                  PosSegment(_Period.daily, 'DAILY'),
                  PosSegment(_Period.weekly, 'WEEKLY'),
                  PosSegment(_Period.monthly, 'MONTHLY'),
                ],
                value: _period,
                onChanged: _setPeriod,
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [title, const SizedBox(height: 10), segment],
                );
              }
              return Row(
                children: [
                  const Expanded(child: title),
                  SizedBox(width: 188, child: segment),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            padding: const EdgeInsets.fromLTRB(4, 10, 10, 2),
            child: _chartSales.isEmpty
                ? const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.show_chart_rounded,
                        size: 36,
                        color: Colors.white24,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Sales will appear here',
                        style: TextStyle(color: Colors.white38, fontSize: 11.5),
                      ),
                    ],
                  )
                : _buildChart(),
          ),
          const SizedBox(height: 8),
          Text(
            chartDetail,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hasSelection
                  ? Colors.white
                  : _chartSales.isEmpty
                  ? const Color(0xFFD4AF37).withValues(alpha: 0.55)
                  : const Color(0xFFD4AF37).withValues(alpha: 0.8),
              fontSize: 11,
              fontStyle: FontStyle.italic,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _navButton(Icons.chevron_left_rounded, () => _addDate(-1)),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showDatePicker,
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          size: 14,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _dateLabel,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _navButton(Icons.chevron_right_rounded, () => _addDate(1)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _navButton(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(icon, color: const Color(0xFFE2E8F0), size: 20),
        ),
      ),
    );
  }

  Widget _buildChart() {
    final n = _chartSales.length;
    var maxSales = 0.0;
    for (final s in _chartSales) {
      if (s.paidTotal > maxSales) maxSales = s.paidTotal;
    }
    final maxY = maxSales <= 0 ? 10.0 : maxSales * 1.2;
    final yInterval = maxY / 5;

    return LineChart(
      LineChartData(
        minX: 0.5,
        maxX: n + 0.5,
        minY: 0,
        maxY: maxY,
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < n; i++)
                FlSpot((i + 1).toDouble(), _chartSales[i].paidTotal),
            ],
            color: const Color(0xFFFFD700),
            barWidth: 3.5,
            isCurved: n > 2,
            curveSmoothness: 0.28,
            preventCurveOverShooting: true,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 3,
                color: const Color(0xFFFFD700),
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x55FFD700), Color(0x00FFD700)],
              ),
            ),
          ),
        ],
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (value) =>
              const FlLine(color: Color(0x14FFFFFF), strokeWidth: 1),
          drawHorizontalLine: true,
        ),
        borderData: FlBorderData(
          show: true,
          border: const Border(
            left: BorderSide(color: Colors.white24, width: 1),
            bottom: BorderSide(color: Colors.white24, width: 1),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            axisNameWidget: const Text(
              'Transactions',
              style: TextStyle(color: Colors.white38, fontSize: 9.5),
            ),
            axisNameSize: 13,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 18,
              interval: 1,
              getTitlesWidget: (value, meta) {
                if (value != value.roundToDouble()) {
                  return const SizedBox.shrink();
                }
                final index = value.toInt();
                if (index < 1 || index > n) return const SizedBox.shrink();
                final show = n <= 10 || index == 1 || index == n;
                if (!show) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  space: 2,
                  child: Text(
                    '$index',
                    style: const TextStyle(color: Colors.white38, fontSize: 9),
                  ),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: const Text(
              'Revenue (₱)',
              style: TextStyle(color: Colors.white38, fontSize: 9.5),
            ),
            axisNameSize: 13,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: yInterval,
              getTitlesWidget: (value, meta) {
                return SideTitleWidget(
                  meta: meta,
                  space: 2,
                  child: Text(
                    value.toStringAsFixed(0),
                    style: const TextStyle(color: Colors.white38, fontSize: 9),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          handleBuiltInTouches: false,
          touchSpotThreshold: 40,
          touchCallback: (event, response) {
            final spots = response?.lineBarSpots;
            if (spots == null || spots.isEmpty) return;
            final isDragOrDown =
                event is FlTapDownEvent ||
                event is FlPanDownEvent ||
                event is FlPanUpdateEvent ||
                event is FlLongPressMoveUpdate;
            if (!isDragOrDown) return;
            final idx = spots.first.spotIndex;
            if (idx != _selectedSaleIndex &&
                idx >= 0 &&
                idx < _chartSales.length) {
              setState(() => _selectedSaleIndex = idx);
            }
          },
          getTouchedSpotIndicator: (barData, spotIndexes) => [
            for (final _ in spotIndexes)
              TouchedSpotIndicatorData(
                const FlLine(color: Color(0x66FFD700), strokeWidth: 1),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, bar, index) =>
                      FlDotCirclePainter(
                        radius: 6,
                        color: const Color(0xFFFFD700),
                        strokeColor: Colors.white,
                        strokeWidth: 1.5,
                      ),
                ),
              ),
          ],
        ),
      ),
      duration: Duration.zero,
    );
  }

  /// Dark glass card with a subtle accent wash.
  Widget _glassCard({
    required Color accent,
    required Widget child,
    VoidCallback? onTap,
    bool tinted = true,
  }) {
    final radius = BorderRadius.circular(20);
    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: tinted
            ? [accent.withValues(alpha: 0.22), const Color(0xFF15161C)]
            : const [Color(0xFF1A1B22), Color(0xFF121318)],
      ),
      borderRadius: radius,
      border: Border.all(color: accent.withValues(alpha: 0.32)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.35),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    );
    if (onTap == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: decoration,
        child: child,
      );
    }
    return Container(
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );
  }

  Widget _cardHeader({
    required String emoji,
    required String title,
    required Color accent,
    String? trailing,
  }) {
    return Row(
      children: [
        IconBadge(emoji: emoji, color: accent, size: 40, radius: 12),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Color(0xFFF1F5F9),
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: const TextStyle(
              color: Color(0xB3D4AF37),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  Widget _statValue(String value, Color color, {double size = 26}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        value,
        maxLines: 1,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _revenueCard() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _glassCard(
        accent: const Color(0xFFA78BFA),
        onTap: _openIncomeReport,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconBadge(
                  emoji: '📊',
                  color: Color(0xFFA78BFA),
                  size: 42,
                  radius: 13,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL REVENUE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        runSpacing: 2,
                        children: [
                          _paymentLegend(
                            const Color(0xFF4ADE80),
                            'Cash: ${peso(_cashRevenue)}',
                          ),
                          _paymentLegend(
                            const Color(0xFF38BDF8),
                            'GCash: ${peso(_gcashRevenue)}',
                          ),
                          _paymentLegend(
                            const Color(0xFFFBBF24),
                            'Utang: ${peso(_utangRevenue)}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Text(
                  'Tap to view ➜',
                  style: TextStyle(
                    color: Color(0xB3D4AF37),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Profits: ',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          peso(_totalProfit),
                          style: const TextStyle(
                            color: Color(0xFF4ADE80),
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      peso(_totalIncome),
                      style: const TextStyle(
                        color: Color(0xFFFFD700),
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentLegend(Color dot, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: Color(0xFFB6C2D4), fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _expensesCard() {
    return _glassCard(
      accent: const Color(0xFFFF6B6B),
      onTap: _openExpenseReport,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            emoji: '💸',
            title: 'TOTAL EXPENSES',
            accent: const Color(0xFFFF6B6B),
            trailing: 'Tap to view ➜',
          ),
          const SizedBox(height: 12),
          _statValue(peso(_totalExpenses), const Color(0xFFFF7B7B)),
        ],
      ),
    );
  }

  Widget _stockValueCard() {
    return _glassCard(
      accent: const Color(0xFF38BDF8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            emoji: '📦',
            title: 'INVENTORY VALUE',
            accent: const Color(0xFF38BDF8),
          ),
          const SizedBox(height: 12),
          _statValue(peso(_stockValue), const Color(0xFF7DD3FC)),
        ],
      ),
    );
  }

  Widget _cashCard() {
    return _glassCard(
      accent: const Color(0xFF4ADE80),
      onTap: () => _showEditCapitalDialog('store_cash'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            emoji: '🏦',
            title: 'CASH ON HAND',
            accent: const Color(0xFF4ADE80),
            trailing: 'Tap to edit ✎',
          ),
          const SizedBox(height: 12),
          _statValue(peso(_storeCash), const Color(0xFF4ADE80)),
        ],
      ),
    );
  }

  Widget _gcashCard() {
    return _glassCard(
      accent: const Color(0xFF38BDF8),
      onTap: () => _showEditCapitalDialog('gcash_balance'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeader(
            emoji: '📱',
            title: 'GCASH BALANCE',
            accent: const Color(0xFF38BDF8),
            trailing: 'Tap to edit ✎',
          ),
          const SizedBox(height: 12),
          _statValue(peso(_gcashBalance), const Color(0xFF38BDF8)),
        ],
      ),
    );
  }

  Widget _staffCard() {
    return _glassCard(
      accent: const Color(0xFFF472B6),
      child: Row(
        children: [
          const IconBadge(
            emoji: '👥',
            color: Color(0xFFF472B6),
            size: 40,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'STAFF ON DUTY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFF1F5F9),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _staffOnDuty,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF9A8D4),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Owns the balance text controller so it is disposed only after the dialog
/// route (including its exit animation) has been removed.
class _EditCapitalDialog extends StatefulWidget {
  const _EditCapitalDialog({required this.isCash, required this.initial});

  final bool isCash;
  final double initial;

  @override
  State<_EditCapitalDialog> createState() => _EditCapitalDialogState();
}

class _EditCapitalDialogState extends State<_EditCapitalDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final isCash = widget.isCash;
    final accent = isCash ? AppColors.success : AppColors.cyan;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: IconBadge(
                  icon: isCash
                      ? Icons.payments_rounded
                      : Icons.account_balance_wallet_rounded,
                  color: accent,
                  size: 54,
                  radius: 18,
                  gradient: true,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isCash ? 'Edit Cash Register' : 'Edit GCash Balance',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: surface.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isCash
                    ? 'Set the current cash on hand'
                    : 'Set the current GCash wallet balance',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: surface.muted),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _controller,
                autofocus: true,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
                decoration: surface.inputDecoration(hint: '0.00'),
                onSubmitted: (value) {
                  final parsed = double.tryParse(value.trim());
                  if (parsed != null) Navigator.of(context).pop(parsed);
                },
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      label: 'Save',
                      color: accent,
                      height: 48,
                      onPressed: () {
                        final parsed = double.tryParse(_controller.text.trim());
                        if (parsed == null) {
                          showToast(context, 'Invalid amount');
                          return;
                        }
                        Navigator.of(context).pop(parsed);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
