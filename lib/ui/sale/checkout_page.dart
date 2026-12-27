import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/capital/capital_controller.dart';
import '../../domain/inventory/line_item.dart';
import '../../domain/sale/register.dart';
import '../../domain/sale/sale_return.dart';
import '../../domain/staff/staff_controller.dart';
import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../utang/customer_picker_dialog.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import 'receipt_preview_page.dart';

/// Checkout screen (port of `CheckoutActivity`): order summary, discount,
/// seller, payment method, amount received / change and the charge action.
class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final TextEditingController _discountController = TextEditingController();
  final TextEditingController _cashController = TextEditingController();

  List<LineItem> _items = [];
  List<String> _sellers = ['Owner'];
  String _seller = 'Owner';
  String _paymentMethod = 'CASH';
  bool _showAmountInput = false;
  double _subtotal = 0;
  double _grandTotal = 0;
  bool _loaded = false;
  bool _charging = false;
  Customer? _selectedCustomer;
  double _selectedCustomerBalance = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _discountController.dispose();
    _cashController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final sale = await Register.instance.getCurrentSale();
    final sellers = <String>['Owner'];
    try {
      final today = DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now());
      final controller = StaffController.instance;
      for (final staff in await controller.getAllStaff()) {
        if (await controller.hasWorkedToday(staff.id, today)) {
          sellers.add(staff.name);
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _items = List<LineItem>.of(sale.allLineItem);
      _subtotal = sale.total;
      _grandTotal = _subtotal < 0 ? 0 : _subtotal;
      _sellers = sellers;
      _seller = 'Owner';
      _loaded = true;
    });
  }

  void _setPaymentMethod(String method) {
    setState(() {
      _paymentMethod = method;
      _showAmountInput = true;
    });
    if (method == 'UTANG' && _selectedCustomer == null) {
      _chooseCustomer();
    }
  }

  Future<void> _chooseCustomer() async {
    final customer = await showCustomerPickerDialog(
      context,
      selectedId: _selectedCustomer?.id,
    );
    if (customer == null || !mounted) return;
    var balance = 0.0;
    try {
      balance = await CustomerController.instance.getBalance(customer.id);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _selectedCustomer = customer;
      _selectedCustomerBalance = balance;
    });
  }

  double get _received => double.tryParse(_cashController.text.trim()) ?? 0.0;

  void _recalculate() {
    setState(() {
      var discount = double.tryParse(_discountController.text.trim()) ?? 0.0;
      if (discount.isNaN || discount.isInfinite || discount < 0) discount = 0;
      _grandTotal = math.max(0, _subtotal - discount);
    });
  }

  String get _amountHint => _paymentMethod == 'CASH'
      ? 'Cash Received (₱)'
      : 'GCash Amount Received (₱)';

  String get _amountFieldHint {
    if (!_showAmountInput) return 'Amount Received (₱)';
    return _amountHint;
  }

  String _quantityText(LineItem item) {
    final product = item.product;
    if (product.isPack) {
      if (item.isPieceSale) {
        final pieces = (item.quantity * product.piecesPerPack).round();
        return '$pieces Pieces x ${peso(product.piecePrice)}';
      }
      return '${item.quantity.toInt()} Pack x ${item.priceAtSale}';
    }
    return '${item.quantity.toInt()}x ₱${item.priceAtSale}';
  }

  Future<void> _onCharge() async {
    if (_charging) return;
    if (_paymentMethod == 'UTANG') {
      final customer = _selectedCustomer;
      if (customer == null) {
        showToast(context, 'Please select a customer for the utang');
        return;
      }
      final confirmed = await showConfirmDialog(
        context,
        title: 'Confirm Utang',
        message: "Charge ${peso(_grandTotal)} to ${customer.name}'s utang?",
        positiveLabel: 'Charge',
      );
      if (!confirmed || !mounted) return;
      await _confirmCharge();
      return;
    }
    final received = _received;
    if (received < _grandTotal) {
      showToast(context, 'Insufficient amount received');
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: 'Confirm Payment',
      message:
          'Are you sure you want to charge ${peso(_grandTotal)} via $_paymentMethod?',
      positiveLabel: 'Charge',
    );
    if (!confirmed || !mounted) return;
    await _confirmCharge();
  }

  Future<void> _confirmCharge() async {
    if (_charging) return;
    final register = Register.instance;
    final sale = register.currentSaleOrNull;
    if (sale == null) return;
    setState(() => _charging = true);
    try {
      final method = _paymentMethod;
      sale.paymentMethod = method;
      sale.sellerName = _seller;
      final saleId = sale.id;
      sale.paidTotal = roundMoney(_grandTotal);
      sale.discount = roundMoney(math.max(0, _subtotal - sale.paidTotal));
      await register.endSale(DateTimeStrategy.getCurrentTime());

      final capital = CapitalController.instance;
      var paid = _grandTotal;
      if (method == 'CASH') {
        await capital.setStoreCash(await capital.getStoreCash() + _grandTotal);
        paid = _received;
      } else if (method == 'GCASH') {
        await capital.setGcashBalance(
          await capital.getGcashBalance() + _grandTotal,
        );
      } else if (method == 'UTANG') {
        final customer = _selectedCustomer;
        if (customer == null) {
          throw StateError('No customer selected for utang');
        }
        await CustomerController.instance.recordCharge(
          customerId: customer.id,
          saleId: saleId,
          amount: _grandTotal,
        );
      }

      if (!mounted) return;
      context.read<AppState>().refreshAll();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ReceiptPreviewPage(saleId: saleId, amountPaid: paid),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _charging = false);
        showToast(context, 'Could not complete the sale');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final received = _received;
    var change = received - _grandTotal;
    if (change < 0) change = 0;

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: const PosBackBar(title: 'Checkout'),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _orderSummaryCard(surface),
                        const SizedBox(height: 12),
                        _breakdownCard(surface),
                        const SizedBox(height: 12),
                        _paymentCard(surface, change),
                      ],
                    ),
                  ),
                ),
                _bottomBar(surface),
              ],
            ),
    );
  }

  Widget _sectionTitle(
    AppSurface surface,
    IconData icon,
    Color color,
    String title,
  ) {
    return Row(
      children: [
        IconBadge(icon: icon, color: color, size: 34, radius: 10),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: surface.muted,
          ),
        ),
      ],
    );
  }

  Widget _orderSummaryCard(AppSurface surface) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(
            surface,
            Icons.receipt_long_rounded,
            AppColors.indigo,
            'ORDER SUMMARY',
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _items.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      _items[i].product.name,
                      style: TextStyle(
                        color: surface.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      _quantityText(_items[i]),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: surface.muted, fontSize: 13),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      peso(_items[i].totalPriceAtSale),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: surface.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i < _items.length - 1)
              Divider(height: 1, color: surface.border),
          ],
        ],
      ),
    );
  }

  Widget _breakdownCard(AppSurface surface) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Subtotal',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: surface.text,
                  ),
                ),
              ),
              Text(
                peso(_subtotal),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: surface.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Discount',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: surface.text,
                  ),
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.right,
                  onChanged: (_) => _recalculate(),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                  decoration: surface
                      .inputDecoration(hint: '₱0.00', dense: true)
                      .copyWith(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: surface.border),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Grand Total',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: surface.text,
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    peso(_grandTotal),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: surface.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentCard(AppSurface surface, double change) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(
            surface,
            Icons.person_rounded,
            AppColors.violet,
            'SELLER',
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: surface.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surface.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _sellers.contains(_seller) ? _seller : _sellers.first,
                dropdownColor: surface.card,
                style: TextStyle(
                  color: surface.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                iconEnabledColor: surface.muted,
                items: [
                  for (final s in _sellers)
                    DropdownMenuItem<String>(value: s, child: Text(s)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _seller = value);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(
            surface,
            Icons.payments_rounded,
            AppColors.success,
            'PAYMENT METHOD',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PaymentTile(
                  label: 'CASH',
                  caption: 'Bills & coins',
                  icon: Icons.payments_rounded,
                  color: AppColors.success,
                  selected: _showAmountInput && _paymentMethod == 'CASH',
                  onTap: () => _setPaymentMethod('CASH'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PaymentTile(
                  label: 'GCASH',
                  caption: 'E-wallet',
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.cyan,
                  selected: _showAmountInput && _paymentMethod == 'GCASH',
                  onTap: () => _setPaymentMethod('GCASH'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _PaymentTile(
            label: 'UTANG',
            caption: 'Charge to a customer account',
            icon: Icons.handshake_rounded,
            color: AppColors.amber,
            selected: _showAmountInput && _paymentMethod == 'UTANG',
            onTap: () => _setPaymentMethod('UTANG'),
          ),
          if (_showAmountInput && _paymentMethod == 'UTANG')
            _utangSection(surface)
          else if (_showAmountInput) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _cashController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: surface.text,
              ),
              decoration: surface
                  .inputDecoration(
                    hint: _amountFieldHint,
                    icon: Icons.payments_outlined,
                  )
                  .copyWith(
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Icon(
                        _paymentMethod == 'CASH'
                            ? Icons.payments_rounded
                            : Icons.account_balance_wallet_rounded,
                        size: 20,
                        color: _paymentMethod == 'CASH'
                            ? AppColors.success
                            : AppColors.cyan,
                      ),
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                    hintStyle: TextStyle(
                      color: surface.faint,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: surface.tint(AppColors.success, 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.paid_rounded,
                    size: 20,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Change:',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: surface.text,
                      ),
                    ),
                  ),
                  Text(
                    peso(change),
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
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

  Widget _utangSection(AppSurface surface) {
    final amberFg = surface.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final customer = _selectedCustomer;
    if (customer == null) {
      final radius = BorderRadius.circular(14);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: CustomPaint(
          painter: DashedRRectPainter(
            color: AppColors.amber.withValues(alpha: 0.75),
            radius: 14,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: _chooseCustomer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const IconBadge(
                      icon: Icons.person_search_rounded,
                      color: AppColors.amber,
                      size: 38,
                      radius: 12,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SELECT CUSTOMER',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: surface.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Choose whose utang this sale goes to',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: surface.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: surface.muted),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final after = _selectedCustomerBalance + _grandTotal;
    final initial = customer.name.isEmpty
        ? '?'
        : customer.name.trim().substring(0, 1).toUpperCase();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surface.tint(AppColors.amber, 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.amber.withValues(alpha: 0.32),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    gradient: AppGradients.amber,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: surface.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Utang now: ${peso(_selectedCustomerBalance)}',
                        style: TextStyle(fontSize: 12, color: surface.muted),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _chooseCustomer,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Change'),
                  style: TextButton.styleFrom(
                    foregroundColor: amberFg,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: surface.tint(AppColors.amber, 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.amber.withValues(alpha: 0.28),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.receipt_long_rounded, size: 20, color: amberFg),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'New utang balance',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: surface.text,
                        ),
                      ),
                      Text(
                        'Includes this ${peso(_grandTotal)} sale',
                        style: TextStyle(fontSize: 11.5, color: surface.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  peso(after),
                  style: TextStyle(
                    color: amberFg,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(AppSurface surface) {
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
          child: PosButton(
            label: 'CHARGE',
            icon: Icons.bolt_rounded,
            color: AppColors.success,
            height: 56,
            width: double.infinity,
            onPressed: _charging ? null : _onCharge,
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.label,
    required this.caption,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String caption;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final radius = BorderRadius.circular(16);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? surface.tint(color, 0.14) : surface.field,
        borderRadius: radius,
        border: Border.all(
          color: selected ? color : surface.border,
          width: selected ? 1.8 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              children: [
                IconBadge(
                  icon: icon,
                  color: color,
                  size: 36,
                  radius: 12,
                  gradient: selected,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: surface.text,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          caption,
                          maxLines: 1,
                          style: TextStyle(
                            color: surface.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.check_circle_rounded, color: color, size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
