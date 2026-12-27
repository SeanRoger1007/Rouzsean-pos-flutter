import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/formatters.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../domain/inventory/stock_adjustment.dart';
import '../../domain/inventory/stock_adjustment_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';

Future<bool?> showStockAdjustmentDialog(BuildContext context, Product product) {
  return showDialog<bool>(
    context: context,
    builder: (_) => StockAdjustmentDialog(product: product),
  );
}

/// Lets the owner write off stock (damaged, expired, lost) or add stock back
/// (found stock, corrections) without a sale.
class StockAdjustmentDialog extends StatefulWidget {
  const StockAdjustmentDialog({super.key, required this.product});

  final Product product;

  @override
  State<StockAdjustmentDialog> createState() => _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState extends State<StockAdjustmentDialog> {
  final TextEditingController _qtyController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  String _type = StockAdjustment.typeRemove;
  String _reason = StockAdjustment.reasonDamaged;
  bool _pieces = false;
  bool _busy = false;
  bool _loaded = false;
  double _stock = 0.0;
  double _avgCost = 0.0;

  bool get _removing => _type == StockAdjustment.typeRemove;
  bool get _supportsPieces =>
      widget.product.isPack && widget.product.piecesPerPack > 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final controller = StockAdjustmentController.instance;
      final stock = await Inventory.instance.stock.getStockSumDoubleById(
        widget.product.id,
      );
      final avgCost = await controller.averageCost(widget.product.id);
      if (!mounted) return;
      setState(() {
        _stock = stock;
        _avgCost = avgCost;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _count => int.tryParse(_qtyController.text.trim()) ?? 0;

  /// Quantity in product units (a piece is stored as a fraction of a pack).
  double get _quantity =>
      _pieces ? _count / widget.product.piecesPerPack : _count.toDouble();

  double get _value =>
      _count > 0 ? (_quantity * _avgCost * 100).roundToDouble() / 100 : 0;

  bool get _exceeds => _removing && _count > 0 && _quantity > _stock + 1e-6;

  String get _unitName {
    if (_pieces) return _count <= 1 ? 'piece' : 'pieces';
    if (_supportsPieces) return 'pack';
    return 'unit';
  }

  String _describeQuantity(double quantity) {
    if (_pieces) {
      final n = quantity.round();
      return '$n ${n == 1 ? 'piece' : 'pieces'}';
    }
    if (_supportsPieces) {
      final n = quantity.round();
      return '$n ${n == 1 ? 'pack' : 'packs'}';
    }
    return '${formatQty(quantity)} ${quantity == 1 ? 'unit' : 'units'}';
  }

  Future<void> _apply() async {
    if (_busy) return;
    final product = widget.product;
    final count = _count;
    if (count <= 0) return;
    final removing = _removing;
    final quantity = _quantity;
    if (removing && _exceeds) return;
    final reason = _reason;
    final value = _value;
    final label = _describeQuantity(quantity);
    if (removing) {
      final remaining = math.max(0.0, _stock - quantity);
      final confirmed = await showConfirmDialog(
        context,
        title: 'Confirm Write-off',
        message:
            'Write off $label of ${product.name} '
            '(${StockAdjustment.reasonLabel(reason)}) worth ${peso(value)}?\n\n'
            'Stock will drop from '
            '${StockAdjustmentController.quantityLabel(product, _stock)} to '
            '${StockAdjustmentController.quantityLabel(product, remaining)}. '
            'It is recorded as an inventory expense; cash is not affected.',
        positiveLabel: 'Write Off',
        positiveColor: AppColors.danger,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final error = await StockAdjustmentController.instance.adjust(
        productId: product.id,
        type: removing ? StockAdjustment.typeRemove : StockAdjustment.typeAdd,
        quantity: quantity,
        reason: reason,
        note: _noteController.text,
      );
      if (!mounted) return;
      if (error != null) {
        showToast(context, error);
        setState(() => _busy = false);
        return;
      }
      showToast(
        context,
        removing
            ? 'Wrote off $label of ${product.name}'
            : 'Added $label to ${product.name}',
      );
      context.read<AppState>().refreshAll();
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      showToast(context, 'Database error.');
      setState(() => _busy = false);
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

  static IconData _reasonIcon(String reason) {
    switch (reason) {
      case StockAdjustment.reasonDamaged:
        return Icons.heart_broken_rounded;
      case StockAdjustment.reasonExpired:
        return Icons.event_busy_rounded;
      case StockAdjustment.reasonLost:
        return Icons.search_off_rounded;
      case StockAdjustment.reasonFound:
        return Icons.add_box_rounded;
      case StockAdjustment.reasonCorrection:
        return Icons.tune_rounded;
      default:
        return Icons.more_horiz_rounded;
    }
  }

  static Color _reasonColor(String reason) {
    switch (reason) {
      case StockAdjustment.reasonDamaged:
        return AppColors.danger;
      case StockAdjustment.reasonExpired:
        return AppColors.amber;
      case StockAdjustment.reasonLost:
        return AppColors.rose;
      case StockAdjustment.reasonFound:
        return AppColors.success;
      case StockAdjustment.reasonCorrection:
        return AppColors.indigo;
      default:
        return AppColors.slate500;
    }
  }

  Widget _reasonChip(AppSurface surface, String reason) {
    final selected = _reason == reason;
    final color = _reasonColor(reason);
    final radius = BorderRadius.circular(12);
    return Material(
      color: selected ? surface.tint(color, 0.2) : surface.field,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? color.withValues(alpha: 0.6) : surface.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _reason = reason),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _reasonIcon(reason),
                size: 15,
                color: selected ? color : surface.muted,
              ),
              const SizedBox(width: 5),
              Text(
                StockAdjustment.reasonLabel(reason),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? surface.text : surface.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryBox(AppSurface surface, Color accent, double value) {
    final subtitle = _exceeds
        ? 'Not enough stock on hand'
        : _avgCost > 0
        ? 'Avg. cost ${peso(_avgCost)} per $_unitName'
        : 'No purchase cost on record';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surface.tint(accent, 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _removing
                    ? Icons.receipt_long_rounded
                    : Icons.trending_up_rounded,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _removing ? 'WRITE-OFF VALUE' : 'STOCK VALUE ADDED',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: surface.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _exceeds ? AppColors.danger : surface.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                peso(value),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 14, color: surface.muted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _removing
                      ? 'Recorded as an inventory expense; cash is not affected.'
                      : 'Increases stock value; not counted as income or expense.',
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final product = widget.product;
    final accent = _removing ? AppColors.danger : AppColors.success;
    final reasons = _removing
        ? StockAdjustment.removeReasons
        : StockAdjustment.addReasons;
    final count = _count;
    final value = _value;
    final canApply = !_busy && count > 0 && !_exceeds;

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
                    icon: Icons.published_with_changes_rounded,
                    color: AppColors.amber,
                    size: 44,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stock Adjustment',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: Icon(Icons.close_rounded, color: surface.muted),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: surface.field,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: surface.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ON HAND',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: surface.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _loaded
                                ? StockAdjustmentController.quantityLabel(
                                    product,
                                    _stock,
                                  )
                                : '…',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: surface.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'AVG. COST',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: surface.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _loaded ? peso(_avgCost) : '…',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: surface.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              PosSegmented<String>(
                items: const [
                  PosSegment(
                    StockAdjustment.typeRemove,
                    'WRITE-OFF',
                    icon: Icons.remove_circle_outline_rounded,
                  ),
                  PosSegment(
                    StockAdjustment.typeAdd,
                    'STOCK IN',
                    icon: Icons.add_circle_outline_rounded,
                  ),
                ],
                value: _type,
                color: accent,
                height: 44,
                onChanged: (value) {
                  if (_type == value) return;
                  setState(() {
                    _type = value;
                    final valid = value == StockAdjustment.typeRemove
                        ? StockAdjustment.removeReasons
                        : StockAdjustment.addReasons;
                    if (!valid.contains(_reason)) _reason = valid.first;
                  });
                },
              ),
              const SizedBox(height: 14),
              _label(surface, 'REASON'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final reason in reasons) _reasonChip(surface, reason),
                ],
              ),
              const SizedBox(height: 14),
              if (_supportsPieces) ...[
                PosSegmented<bool>(
                  items: const [
                    PosSegment(false, 'BY PACK'),
                    PosSegment(true, 'BY PIECE'),
                  ],
                  value: _pieces,
                  color: AppColors.cyan,
                  height: 40,
                  onChanged: (value) {
                    if (_pieces == value) return;
                    setState(() {
                      _pieces = value;
                      _qtyController.clear();
                    });
                  },
                ),
                const SizedBox(height: 14),
              ],
              _label(
                surface,
                _removing
                    ? 'QUANTITY TO WRITE OFF (${_pieces
                          ? 'PIECES'
                          : _supportsPieces
                          ? 'PACKS'
                          : 'UNITS'})'
                    : 'QUANTITY TO ADD (${_pieces
                          ? 'PIECES'
                          : _supportsPieces
                          ? 'PACKS'
                          : 'UNITS'})',
              ),
              TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  color: surface.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: surface
                    .inputDecoration(hint: '0', icon: Icons.numbers_rounded)
                    .copyWith(
                      errorText: _exceeds ? 'Not enough stock on hand' : null,
                    ),
                onSubmitted: (_) => canApply ? _apply() : null,
              ),
              const SizedBox(height: 14),
              _label(surface, 'NOTE'),
              TextField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'Optional, e.g. box torn during delivery',
                  icon: Icons.notes_rounded,
                ),
              ),
              const SizedBox(height: 16),
              _summaryBox(surface, accent, value),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: PosButton(
                      label: _removing ? 'WRITE OFF' : 'ADD STOCK',
                      color: accent,
                      height: 48,
                      icon: _removing
                          ? Icons.remove_circle_outline_rounded
                          : Icons.add_circle_outline_rounded,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      onPressed: canApply ? _apply : null,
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
