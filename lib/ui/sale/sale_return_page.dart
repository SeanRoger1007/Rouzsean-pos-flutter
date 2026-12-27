import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/inventory/line_item.dart';
import '../../domain/sale/sale.dart';
import '../../domain/sale/sale_ledger.dart';
import '../../domain/sale/sale_return.dart';
import '../../domain/sale/sale_return_controller.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';

/// Void / refund screen for one completed sale: pick item quantities to
/// refund, or void whatever is left of the whole sale.
class SaleReturnPage extends StatefulWidget {
  const SaleReturnPage({super.key, required this.saleId});

  final int saleId;

  @override
  State<SaleReturnPage> createState() => _SaleReturnPageState();
}

class _SaleReturnPageState extends State<SaleReturnPage> with PosPageState {
  final TextEditingController _reasonController = TextEditingController();

  Sale? _sale;
  SaleRefundState? _state;
  Map<int, double> _selected = {};
  String _customerName = '';
  double _customerBalance = 0;
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    Sale? sale;
    var returns = <SaleReturn>[];
    try {
      sale = await SaleLedger.instance.getSaleById(widget.saleId);
      returns = await SaleReturnController.instance.getReturnsForSale(
        widget.saleId,
      );
    } catch (_) {}

    var customerName = '';
    var balance = 0.0;
    if (sale != null && sale.paymentMethod == 'UTANG') {
      try {
        final customers = CustomerController.instance;
        final charge = await customers.getChargeForSale(sale.id);
        if (charge != null) {
          final customer = await customers.getCustomerById(charge.customerId);
          customerName = customer?.name ?? '';
          balance = await customers.getBalance(charge.customerId);
        }
      } catch (_) {}
    }

    if (!isCurrent(token)) return;
    final state = sale == null ? null : SaleRefundState(sale, returns);
    final cleaned = <int, double>{};
    if (state != null) {
      final returned = state.returnedQtyByLine;
      for (final line in sale!.allLineItem) {
        final qty = _selected[line.id] ?? 0.0;
        final left = state.remainingQty(line, returned);
        if (qty > 0 && left > 0) cleaned[line.id] = qty > left ? left : qty;
      }
    }
    setState(() {
      _sale = sale;
      _state = state;
      _selected = cleaned;
      _customerName = customerName;
      _customerBalance = balance;
      _loaded = true;
    });
  }

  Color _roseFg(AppSurface surface) =>
      surface.isDark ? const Color(0xFFFB7185) : const Color(0xFFBE123C);

  Color _dangerFg(AppSurface surface) =>
      surface.isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  bool get _canAdjust {
    final sale = _sale;
    final state = _state;
    if (sale == null || state == null) return false;
    return sale.status == 'ENDED' && !sale.voided && !state.fullyRefunded;
  }

  Map<int, double> get _selection => {
    for (final entry in _selected.entries)
      if (entry.value > 0) entry.key: entry.value,
  };

  double get _refundAmount => _state?.amountFor(_selection) ?? 0.0;

  bool get _utangShort {
    final sale = _sale;
    return sale != null &&
        sale.paymentMethod == 'UTANG' &&
        _refundAmount > _customerBalance + 0.005;
  }

  static double _stepOf(LineItem line) =>
      line.isPieceSale && line.product.piecesPerPack > 0
      ? 1 / line.product.piecesPerPack
      : 1.0;

  static int _countOf(LineItem line, double qty) {
    if (line.isPieceSale && line.product.piecesPerPack > 0) {
      return (qty * line.product.piecesPerPack).round();
    }
    return qty.round();
  }

  int _maxCount(LineItem line) {
    final state = _state;
    if (state == null) return 0;
    final left = state.remainingQty(line);
    if (left <= 0) return 0;
    return _countOf(line, left);
  }

  int _selectedCount(LineItem line) => _countOf(line, _selected[line.id] ?? 0);

  void _setCount(LineItem line, int count) {
    final max = _maxCount(line);
    var next = count;
    if (next < 0) next = 0;
    if (next > max) next = max;
    setState(() {
      if (next <= 0) {
        _selected.remove(line.id);
      } else {
        _selected[line.id] = next * _stepOf(line);
      }
    });
  }

  bool get _allSelected {
    final sale = _sale;
    if (sale == null || _selected.isEmpty) return false;
    for (final line in sale.allLineItem) {
      final max = _maxCount(line);
      if (max > 0 && _selectedCount(line) < max) return false;
    }
    return true;
  }

  void _toggleSelectAll() {
    final sale = _sale;
    if (sale == null) return;
    setState(() {
      if (_allSelected) {
        _selected = {};
      } else {
        _selected = {};
        for (final line in sale.allLineItem) {
          final max = _maxCount(line);
          if (max > 0) _selected[line.id] = max * _stepOf(line);
        }
      }
    });
  }

  static String _qtyLabel(LineItem line, double qty) {
    if (line.isPieceSale && line.product.piecesPerPack > 0) {
      return '${(qty * line.product.piecesPerPack).round()} pcs';
    }
    if (line.product.isPack) return '${formatQty(qty)} pk';
    return formatQty(qty);
  }

  String _accountSentence(Sale sale, double amount) {
    if (sale.paymentMethod == 'GCASH') {
      return '${peso(amount)} will be taken from the GCash Balance.';
    }
    if (sale.paymentMethod == 'UTANG') {
      final name = _customerName.isEmpty ? 'the customer' : _customerName;
      return "${peso(amount)} will be deducted from $name's utang.";
    }
    return '${peso(amount)} will be taken from the Cash Register.';
  }

  Future<void> _confirmRefund() async {
    if (_busy) return;
    final sale = _sale;
    final state = _state;
    if (sale == null || state == null) return;
    final selection = Map<int, double>.of(_selection);
    final amount = state.amountFor(selection);
    if (selection.isEmpty || amount <= 0) return;
    final parts = <String>[];
    for (final line in sale.allLineItem) {
      final qty = selection[line.id] ?? 0.0;
      if (qty <= 0) continue;
      parts.add('${_countOf(line, qty)} x ${line.product.name}');
    }
    final ok = await showConfirmDialog(
      context,
      title: 'Confirm Refund',
      message:
          'Refund ${peso(amount)} for ${parts.join(', ')} from Sale #${sale.id}?\n\n'
          '${_accountSentence(sale, amount)} The items go back to stock.',
      positiveLabel: 'Refund',
      positiveColor: AppColors.rose,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final error = await SaleReturnController.instance.refundItems(
      saleId: sale.id,
      quantities: selection,
      reason: _reasonController.text,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() => _busy = false);
      showToast(context, error, long: true);
      return;
    }
    _reasonController.clear();
    showToast(context, 'Refund recorded');
    app.refreshAll();
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmVoid() async {
    if (_busy) return;
    final sale = _sale;
    final state = _state;
    if (sale == null || state == null) return;
    final amount = state.remainingAmount;
    final ok = await showConfirmDialog(
      context,
      title: 'Void Sale',
      message:
          'Void Sale #${sale.id} and reverse ${peso(amount)}?\n\n'
          'All remaining items go back to stock. ${_accountSentence(sale, amount)} '
          'This cannot be undone.',
      positiveLabel: 'Void Sale',
      positiveColor: AppColors.danger,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final error = await SaleReturnController.instance.voidSale(
      saleId: sale.id,
      reason: _reasonController.text,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() => _busy = false);
      showToast(context, error, long: true);
      return;
    }
    _reasonController.clear();
    showToast(context, 'Sale voided');
    app.refreshAll();
    Navigator.of(context).pop(true);
  }

  String _returnSummary(SaleReturn saleReturn) {
    final byLine = <int, LineItem>{
      for (final line in _sale?.allLineItem ?? const <LineItem>[])
        line.id: line,
    };
    final parts = <String>[];
    for (final item in saleReturn.items) {
      final line = byLine[item.lineItemId];
      final qty = item.isPieceSale && line != null
          ? _qtyLabel(line, item.quantity)
          : formatQty(item.quantity);
      parts.add('$qty x ${line?.product.name ?? 'Item #${item.productId}'}');
    }
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final sale = _sale;
    final state = _state;
    return Scaffold(
      backgroundColor: surface.bg,
      appBar: const PosBackBar(
        title: 'Void / Refund',
        backgroundColor: AppColors.rose,
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : sale == null || state == null
          ? _notFound(surface)
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    children: [
                      _saleCard(surface, sale, state),
                      const SizedBox(height: 12),
                      if (_canAdjust)
                        ..._adjustSection(surface, sale, state)
                      else
                        _statusBanner(surface, sale, state),
                      if (state.returns.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _sectionLabel(
                          surface,
                          'RETURN HISTORY',
                          state.returns.length,
                        ),
                        const SizedBox(height: 8),
                        for (final entry in state.returns.reversed)
                          _returnTile(surface, entry),
                      ],
                    ],
                  ),
                ),
                if (_canAdjust) _bottomBar(surface, sale, state),
              ],
            ),
    );
  }

  Widget _notFound(AppSurface surface) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_rounded, size: 48, color: surface.faint),
            const SizedBox(height: 10),
            Text(
              'Sale not found',
              style: TextStyle(
                color: surface.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(AppSurface surface, String text, int count) {
    return Row(
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: surface.muted,
          ),
        ),
        const SizedBox(width: 8),
        PillChip(label: '$count', color: AppColors.rose, fontSize: 10),
      ],
    );
  }

  Widget _saleCard(AppSurface surface, Sale sale, SaleRefundState state) {
    final method = sale.paymentMethod.isEmpty ? 'CASH' : sale.paymentMethod;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBadge(
                icon: Icons.receipt_long_rounded,
                color: AppColors.indigo,
                size: 40,
                radius: 12,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sale #${sale.id}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: surface.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${sale.endTime ?? ''} • $method',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: surface.muted),
                    ),
                    if (sale.paymentMethod == 'UTANG' &&
                        _customerName.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Customer: $_customerName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: surface.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'PAID',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: surface.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    peso(sale.paidTotal),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (state.returnedAmount > 0.005) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: surface.tint(AppColors.rose, 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.assignment_return_rounded,
                    size: 15,
                    color: _roseFg(surface),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Already returned',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: surface.text,
                      ),
                    ),
                  ),
                  Text(
                    '−${peso(state.returnedAmount)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _roseFg(surface),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _adjustSection(
    AppSurface surface,
    Sale sale,
    SaleRefundState state,
  ) {
    return [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'SELECT ITEMS TO REFUND',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: surface.muted,
                ),
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _toggleSelectAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                foregroundColor: _roseFg(surface),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(_allSelected ? 'Clear selection' : 'Select all'),
            ),
          ],
        ),
      ),
      for (final line in sale.allLineItem) _lineTile(surface, line),
      const SizedBox(height: 6),
      TextField(
        controller: _reasonController,
        style: TextStyle(color: surface.text, fontSize: 14),
        decoration: surface.inputDecoration(
          hint: 'Reason (optional)',
          icon: Icons.notes_rounded,
          dense: true,
        ),
      ),
      const SizedBox(height: 12),
      _summaryBox(surface, sale),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(
          'Voiding cancels the whole sale and reverses ${peso(state.remainingAmount)}.',
          style: TextStyle(fontSize: 11.5, color: surface.muted),
        ),
      ),
    ];
  }

  Widget _lineTile(AppSurface surface, LineItem line) {
    final state = _state!;
    final max = _maxCount(line);
    final count = _selectedCount(line);
    final returnedQty = line.quantity - state.remainingQty(line);
    final p = line.product;

    final String priceText;
    if (p.isPack && line.isPieceSale) {
      priceText = '${peso(p.piecePrice)} / pc';
    } else if (p.isPack) {
      priceText = '${peso(line.unitPriceAtSale)} / pk';
    } else {
      priceText = peso(line.unitPriceAtSale);
    }
    final subtitle = StringBuffer(
      'Sold ${_qtyLabel(line, line.quantity)} • $priceText',
    );
    if (returnedQty > 1e-6) {
      subtitle.write(' • ${_qtyLabel(line, returnedQty)} returned');
    }
    final lineRefund = count > 0
        ? state.amountFor({line.id: count * _stepOf(line)})
        : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
      ),
      child: Row(
        children: [
          IconBadge(
            icon: Icons.inventory_2_rounded,
            color: count > 0 ? AppColors.rose : AppColors.indigo,
            size: 38,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle.toString(),
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
                if (count > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      'Refund −${peso(lineRefund)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _roseFg(surface),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (max == 0)
            const PillChip(
              label: 'RETURNED',
              color: AppColors.success,
              fontSize: 9,
            )
          else
            _stepper(surface, line, count, max),
        ],
      ),
    );
  }

  Widget _stepper(AppSurface surface, LineItem line, int count, int max) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepButton(
          surface,
          Icons.remove_rounded,
          count > 0 ? () => _setCount(line, count - 1) : null,
          tooltip: 'Less ${line.product.name}',
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$count',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: count > 0 ? surface.text : surface.muted,
            ),
          ),
        ),
        _stepButton(
          surface,
          Icons.add_rounded,
          count < max ? () => _setCount(line, count + 1) : null,
          tooltip: 'More ${line.product.name}',
        ),
      ],
    );
  }

  Widget _stepButton(
    AppSurface surface,
    IconData icon,
    VoidCallback? onTap, {
    required String tooltip,
  }) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: enabled
            ? surface.tint(AppColors.rose, 0.12)
            : surface.tint(surface.muted, 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: surface.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              icon,
              size: 18,
              color: enabled ? _roseFg(surface) : surface.faint,
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryBox(AppSurface surface, Sale sale) {
    final amount = _refundAmount;
    final short = _utangShort;
    final accent = short ? AppColors.danger : AppColors.rose;
    final fg = short ? _dangerFg(surface) : _roseFg(surface);
    final String caption;
    if (sale.paymentMethod == 'GCASH') {
      caption = 'Paid out from GCash Balance';
    } else if (sale.paymentMethod == 'UTANG') {
      caption = _customerName.isEmpty
          ? "Deducted from the customer's utang"
          : "Deducted from $_customerName's utang";
    } else {
      caption = 'Paid out from Cash Register';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surface.tint(accent, 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.assignment_return_rounded, size: 20, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REFUND AMOUNT',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
                if (short)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${_customerName.isEmpty ? 'The customer' : _customerName} only owes ${peso(_customerBalance)} now',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _dangerFg(surface),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            peso(amount),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: short ? AppColors.danger : fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBanner(AppSurface surface, Sale sale, SaleRefundState state) {
    final voided = sale.voided;
    final color = voided ? AppColors.danger : AppColors.success;
    final title = voided ? 'Sale Voided' : 'Fully Refunded';
    final String message;
    if (voided) {
      final when = state.returns.isNotEmpty
          ? DateTimeStrategy.formatToAmPm(state.returns.last.date)
          : '';
      message = when.isEmpty
          ? 'This sale was cancelled. ${peso(state.returnedAmount)} was reversed and the items went back to stock.'
          : 'This sale was cancelled at $when. ${peso(state.returnedAmount)} was reversed and the items went back to stock.';
    } else {
      message =
          'Every item from this sale has been returned. ${peso(state.returnedAmount)} was given back.';
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface.tint(color, 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          IconBadge(
            icon: voided ? Icons.block_rounded : Icons.check_circle_rounded,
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
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12,
                    color: surface.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _returnTile(AppSurface surface, SaleReturn entry) {
    final isVoid = entry.isVoid;
    final color = isVoid ? AppColors.danger : AppColors.rose;
    final fg = isVoid ? _dangerFg(surface) : _roseFg(surface);
    final summary = _returnSummary(entry);
    final details = <String>[
      if (summary.isNotEmpty) summary,
      DateTimeStrategy.formatToAmPm(entry.date),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
      ),
      child: Row(
        children: [
          IconBadge(
            icon: isVoid
                ? Icons.block_rounded
                : Icons.assignment_return_rounded,
            color: color,
            size: 38,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isVoid ? 'Sale voided' : 'Items refunded',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details.join(' • '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
                if (entry.reason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      entry.reason,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                        color: surface.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '−${peso(entry.amount)}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(AppSurface surface, Sale sale, SaleRefundState state) {
    final amount = _refundAmount;
    final canRefund =
        !_busy && _selection.isNotEmpty && amount > 0 && !_utangShort;
    final voidAmount = state.remainingAmount;
    final voidBlocked =
        _busy ||
        (sale.paymentMethod == 'UTANG' &&
            voidAmount > _customerBalance + 0.005);
    return Container(
      decoration: BoxDecoration(
        color: surface.card,
        border: Border(top: BorderSide(color: surface.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: surface.isDark ? 0.5 : 0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: voidBlocked ? null : _confirmVoid,
                  icon: const Icon(Icons.block_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('VOID SALE'),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: AppColors.danger,
                    disabledForegroundColor: surface.faint,
                    side: BorderSide(
                      color: voidBlocked
                          ? surface.border
                          : AppColors.danger.withValues(alpha: 0.6),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PosButton(
                  label: 'REFUND',
                  icon: Icons.assignment_return_rounded,
                  color: AppColors.rose,
                  height: 48,
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    fontSize: 13,
                  ),
                  onPressed: canRefund ? _confirmRefund : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
