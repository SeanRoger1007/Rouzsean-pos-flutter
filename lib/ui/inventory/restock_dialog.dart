import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> showRestockDialog(BuildContext context, Product product) {
  return showDialog<void>(
    context: context,
    builder: (_) => RestockDialog(product: product),
  );
}

/// Port of `RestockDialogFragment`: adds a product lot and logs the purchase
/// as an "Inventory" expense.
class RestockDialog extends StatefulWidget {
  const RestockDialog({super.key, required this.product});

  final Product product;

  @override
  State<RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends State<RestockDialog> {
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prefillLatestCost();
  }

  Future<void> _prefillLatestCost() async {
    try {
      final lots = await Inventory.instance.stock.getProductLotByProductId(
        widget.product.id,
      );
      if (!mounted || lots.isEmpty) return;
      _costController.text = lots.last.unitCost.toString();
    } catch (_) {}
  }

  @override
  void dispose() {
    _costController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _logRestockExpense(
    String productName,
    int qty,
    double cost,
  ) async {
    final finance = FinanceController.instance;
    final catId = await finance.findOrCreateCategory('Inventory', 'EXPENSE');
    if (catId != -1) {
      await finance.addTransaction(
        catId,
        qty * cost,
        DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
        'CASH',
        'Restock: $productName ($qty x $cost)',
        'EXPENSE',
      );
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final qtyStr = _qtyController.text.trim();
    final costStr = _costController.text.trim();
    if (qtyStr.isEmpty || costStr.isEmpty) {
      showToast(context, 'Please enter both quantity and cost.');
      return;
    }
    final qty = int.tryParse(qtyStr);
    final cost = double.tryParse(costStr);
    if (qty == null || cost == null) {
      showToast(context, 'Invalid number format.');
      return;
    }
    if (qty <= 0) {
      showToast(context, 'Quantity must be greater than zero.');
      return;
    }
    if (cost < 0) {
      showToast(context, 'Invalid number format.');
      return;
    }
    setState(() => _busy = true);
    try {
      final product = widget.product;
      final success = await Inventory.instance.stock.addProductLot(
        DateTimeStrategy.getCurrentTime(),
        qty.toDouble(),
        product,
        cost,
      );
      if (!mounted) return;
      if (success) {
        await _logRestockExpense(product.name, qty, cost);
        if (!mounted) return;
        showToast(context, 'Restocked $qty units of ${product.name}');
        context.read<AppState>().refreshAll();
        Navigator.of(context).pop();
      } else {
        showToast(context, 'Failed to restock.');
      }
    } catch (_) {
      if (mounted) showToast(context, 'Database error.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(AppSurface surface, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: surface.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final qty = int.tryParse(_qtyController.text.trim()) ?? 0;
    final cost = double.tryParse(_costController.text.trim()) ?? 0.0;
    final total = (qty > 0 && cost > 0) ? qty * cost : 0.0;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.inventory_rounded,
                    color: AppColors.success,
                    size: 48,
                    radius: 15,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Restock: ${widget.product.name}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Adds stock and logs the purchase as an expense',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _label(surface, 'Purchase Cost (Per Unit)'),
              TextField(
                controller: _costController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  color: surface.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: surface.inputDecoration(
                  hint: '0.00',
                  icon: Icons.sell_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Quantity to Add'),
              TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  color: surface.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: surface.inputDecoration(
                  hint: '0',
                  icon: Icons.numbers_rounded,
                ),
                onSubmitted: (_) => _confirm(),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: surface.tint(AppColors.pink, 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.pink.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      size: 18,
                      color: AppColors.pink,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Total purchase cost',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: surface.text,
                        ),
                      ),
                    ),
                    Text(
                      peso(total),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.pink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      label: 'CONFIRM',
                      color: AppColors.green,
                      height: 48,
                      icon: Icons.check_rounded,
                      onPressed: _busy ? null : _confirm,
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
