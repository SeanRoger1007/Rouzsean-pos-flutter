import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../domain/inventory/stock_adjustment.dart';
import '../../domain/inventory/stock_adjustment_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';

/// History of stock write-offs and stock-in corrections.
class StockAdjustmentsPage extends StatefulWidget {
  const StockAdjustmentsPage({super.key});

  @override
  State<StockAdjustmentsPage> createState() => _StockAdjustmentsPageState();
}

class _StockAdjustmentsPageState extends State<StockAdjustmentsPage>
    with PosPageState {
  List<StockAdjustment> _adjustments = [];
  Map<int, Product> _products = {};
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final adjustments = await StockAdjustmentController.instance
          .getAllAdjustments();
      final products = await Inventory.instance.productCatalog.getAllProduct();
      if (!isCurrent(token)) return;
      setState(() {
        _adjustments = adjustments;
        _products = {for (final p in products) p.id: p};
        _loaded = true;
      });
    } catch (e) {
      debugPrint('StockAdjustmentsPage reload failed: $e');
    }
  }

  Widget _summaryTile(
    AppSurface surface, {
    required String label,
    required double total,
    required int count,
    required Color color,
    required Color fg,
    required IconData icon,
  }) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: icon, color: color, size: 30, radius: 10),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: surface.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              peso(total),
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$count ${count == 1 ? 'record' : 'records'}',
            style: TextStyle(fontSize: 11, color: surface.muted),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    AppSurface surface,
    StockAdjustment adjustment,
    Color redFg,
    Color greenFg,
  ) {
    final product = _products[adjustment.productId];
    final name = product?.name ?? 'Product #${adjustment.productId}';
    final qtyLabel = product != null
        ? StockAdjustmentController.quantityLabel(product, adjustment.quantity)
        : formatQty(adjustment.quantity);
    final color = adjustment.isRemoval ? AppColors.danger : AppColors.success;
    final fg = adjustment.isRemoval ? redFg : greenFg;
    final sign = adjustment.isRemoval ? '−' : '+';

    return SoftCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: adjustment.isRemoval
                ? Icons.trending_down_rounded
                : Icons.trending_up_rounded,
            color: color,
            size: 40,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$qtyLabel • ${StockAdjustment.reasonLabel(adjustment.reason)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: surface.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  DateTimeStrategy.formatToAmPm(adjustment.date),
                  style: TextStyle(fontSize: 11, color: surface.faint),
                ),
                if (adjustment.note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    adjustment.note,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: surface.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$sign${peso(adjustment.totalCost)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                adjustment.isRemoval ? 'Write-off' : 'Stock in',
                style: TextStyle(fontSize: 10.5, color: surface.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(AppSurface surface) {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Column(
        children: [
          Icon(Icons.history_rounded, size: 52, color: surface.faint),
          const SizedBox(height: 10),
          Text(
            'No stock adjustments yet',
            style: TextStyle(
              color: surface.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Write-offs and stock corrections will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: surface.muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final redFg = surface.isDark ? const Color(0xFFF87171) : AppColors.danger;
    final greenFg = surface.isDark
        ? const Color(0xFF4ADE80)
        : AppColors.success;
    var writeOffTotal = 0.0;
    var addedTotal = 0.0;
    var writeOffCount = 0;
    var addedCount = 0;
    for (final a in _adjustments) {
      if (a.isRemoval) {
        writeOffTotal += a.totalCost;
        writeOffCount++;
      } else {
        addedTotal += a.totalCost;
        addedCount++;
      }
    }

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: const PosBackBar(title: 'Stock Adjustments'),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _summaryTile(
                        surface,
                        label: 'WRITTEN OFF',
                        total: writeOffTotal,
                        count: writeOffCount,
                        color: AppColors.danger,
                        fg: redFg,
                        icon: Icons.remove_circle_outline_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryTile(
                        surface,
                        label: 'STOCK ADDED',
                        total: addedTotal,
                        count: addedCount,
                        color: AppColors.success,
                        fg: greenFg,
                        icon: Icons.add_circle_outline_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_adjustments.isEmpty)
                  _emptyState(surface)
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 8),
                    child: Text(
                      'HISTORY',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: surface.muted,
                      ),
                    ),
                  ),
                  for (final a in _adjustments)
                    _tile(surface, a, redFg, greenFg),
                ],
              ],
            ),
    );
  }
}
