import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';
import 'customer_form_dialog.dart';

/// One customer's utang: outstanding balance, payment recording and the full
/// charge / payment history.
class CustomerDetailPage extends StatefulWidget {
  const CustomerDetailPage({super.key, required this.customerId});

  final int customerId;

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage>
    with PosPageState {
  Customer? _customer;
  double _balance = 0;
  List<CustomerLedgerEntry> _entries = [];
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final controller = CustomerController.instance;
      final customer = await controller.getCustomerById(widget.customerId);
      final balance = await controller.getBalance(widget.customerId);
      final entries = await controller.getEntries(widget.customerId);
      if (!isCurrent(token)) return;
      setState(() {
        _customer = customer;
        _balance = balance;
        _entries = entries;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('Customer detail reload failed: $e');
    }
  }

  Future<void> _recordPayment() async {
    final customer = _customer;
    if (customer == null || _balance <= 0.005) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _RecordPaymentDialog(customer: customer, balance: _balance),
    );
    if (saved == true && mounted) {
      showToast(context, 'Payment recorded');
      app.refreshAll();
    }
  }

  Future<void> _editCustomer() async {
    final customer = _customer;
    if (customer == null) return;
    final updated = await showCustomerFormDialog(context, customer: customer);
    if (updated != null && mounted) app.refreshAll();
  }

  Future<void> _deleteCustomer() async {
    final customer = _customer;
    if (customer == null) return;
    if (_entries.isNotEmpty) {
      await showMessageDialog(
        context,
        title: 'Cannot Delete',
        message:
            '${customer.name} has utang history (charges or payments). Only customers with no history can be deleted.',
        buttonLabel: 'Close',
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Customer',
      message: 'Are you sure you want to delete ${customer.name}?',
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await CustomerController.instance.deleteCustomer(customer.id);
    if (!mounted) return;
    final appState = app;
    Navigator.of(context).pop();
    appState.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final customer = _customer;
    final amberFg = surface.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final greenFg = surface.isDark
        ? const Color(0xFF4ADE80)
        : AppColors.success;

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: PosBackBar(
        title: 'Customer Utang',
        actions: [
          if (customer != null)
            IconButton(
              tooltip: 'Edit customer',
              icon: const Icon(Icons.edit_rounded, color: Colors.white),
              onPressed: _editCustomer,
            ),
          IconButton(
            tooltip: 'Delete customer',
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            onPressed: _deleteCustomer,
          ),
        ],
      ),
      body: !_loaded || customer == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                _balanceCard(surface, customer, amberFg),
                const SizedBox(height: 12),
                PosButton(
                  label: 'RECORD PAYMENT',
                  icon: Icons.payments_rounded,
                  color: AppColors.success,
                  height: 50,
                  width: double.infinity,
                  onPressed: _balance > 0.005 ? _recordPayment : null,
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      'UTANG HISTORY',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: surface.muted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    PillChip(
                      label: '${_entries.length}',
                      color: AppColors.amber,
                      fontSize: 10,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      children: [
                        Icon(
                          Icons.receipt_long_rounded,
                          size: 40,
                          color: surface.faint,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No utang records yet.',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: surface.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Charges made at checkout and payments will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: surface.faint,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final entry in _entries)
                    _entryTile(surface, entry, amberFg, greenFg),
              ],
            ),
    );
  }

  Widget _balanceCard(AppSurface surface, Customer customer, Color amberFg) {
    final hasBalance = _balance > 0.005;
    final initial = customer.name.isEmpty
        ? '?'
        : customer.name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: hasBalance ? AppGradients.amber : AppGradients.green,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: (hasBalance ? AppColors.amber : AppColors.success)
                .withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (customer.phone.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.phone_rounded,
                              size: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                customer.phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            hasBalance ? 'OUTSTANDING BALANCE' : 'ALL PAID UP',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              peso(_balance < 0 ? 0 : _balance),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entryTile(
    AppSurface surface,
    CustomerLedgerEntry entry,
    Color amberFg,
    Color greenFg,
  ) {
    final isCharge = entry.isCharge;
    final isPayment = entry.isPayment;
    final color = isCharge ? AppColors.amber : AppColors.success;
    final String title;
    final IconData icon;
    if (isCharge) {
      title = 'Utang charge';
      icon = Icons.shopping_bag_rounded;
    } else if (isPayment) {
      title = 'Payment received';
      icon = Icons.payments_rounded;
    } else {
      title = 'Charge reversed';
      icon = Icons.undo_rounded;
    }
    final details = <String>[];
    if (!isPayment && entry.saleId > 0) details.add('Sale #${entry.saleId}');
    if (isPayment && entry.account.isNotEmpty) {
      details.add(entry.account == 'GCASH' ? 'GCash Balance' : 'Cash Register');
    }
    details.add(DateTimeStrategy.formatToAmPm(entry.date));
    final sign = isCharge ? '+' : '-';
    final amountColor = isCharge ? amberFg : greenFg;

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
          IconBadge(icon: icon, color: color, size: 38, radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details.join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
                if (entry.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      entry.note,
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
            '$sign${peso(entry.amount)}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordPaymentDialog extends StatefulWidget {
  const _RecordPaymentDialog({required this.customer, required this.balance});

  final Customer customer;
  final double balance;

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  String _account = 'CASH';
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double get _amount {
    final value = double.tryParse(_amountController.text.trim());
    if (value == null || value.isNaN || value.isInfinite) return 0;
    return value;
  }

  void _fillFullBalance() {
    final text = widget.balance.toStringAsFixed(2);
    _amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = _amount;
    if (amount <= 0) {
      showToast(context, 'Invalid amount');
      return;
    }
    if (amount > widget.balance + 0.005) {
      showToast(context, 'Amount exceeds the utang balance');
      return;
    }
    setState(() => _saving = true);
    try {
      final ok = await CustomerController.instance.recordPayment(
        customerId: widget.customer.id,
        amount: amount,
        account: _account,
        note: _noteController.text,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _saving = false);
        showToast(context, 'Could not record the payment');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Could not record the payment');
    }
  }

  Widget _label(AppSurface surface, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
        color: surface.muted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final amberFg = surface.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final amount = _amount;
    final remaining = amount <= 0 || amount > widget.balance
        ? widget.balance
        : math.max(0.0, widget.balance - amount);
    // Keep the preview honest when the typed amount exceeds the balance.
    final exceeds = amount > widget.balance + 0.005;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.payments_rounded,
                    color: AppColors.success,
                    size: 46,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Record Payment',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.customer.name} • Utang ${peso(widget.balance)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: surface.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _label(surface, 'Amount Paid (₱)')),
                  TextButton(
                    onPressed: _fillFullBalance,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      foregroundColor: AppColors.success,
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text('Pay full (${peso(widget.balance)})'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
                decoration: surface.inputDecoration(
                  hint: '0.00',
                  icon: Icons.payments_rounded,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: surface.tint(
                    exceeds ? AppColors.danger : AppColors.amber,
                    0.1,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: (exceeds ? AppColors.danger : AppColors.amber)
                        .withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      exceeds
                          ? Icons.error_outline_rounded
                          : Icons.account_balance_wallet_rounded,
                      size: 20,
                      color: exceeds ? AppColors.danger : amberFg,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        exceeds ? 'Exceeds balance' : 'Remaining utang',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: exceeds ? AppColors.danger : surface.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      peso(remaining),
                      style: TextStyle(
                        color: exceeds ? AppColors.danger : amberFg,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'PAID TO'),
              const SizedBox(height: 6),
              PosSegmented<String>(
                height: 46,
                fontSize: 12.5,
                color: AppColors.success,
                items: const [
                  PosSegment<String>(
                    'CASH',
                    'Cash Register',
                    icon: Icons.payments_rounded,
                  ),
                  PosSegment<String>(
                    'GCASH',
                    'GCash Balance',
                    icon: Icons.account_balance_wallet_rounded,
                  ),
                ],
                value: _account,
                onChanged: (value) => setState(() => _account = value),
              ),
              const SizedBox(height: 14),
              _label(surface, 'NOTES'),
              const SizedBox(height: 6),
              TextField(
                controller: _noteController,
                style: TextStyle(fontSize: 14, color: surface.text),
                decoration: surface.inputDecoration(
                  hint: 'Notes (optional)',
                  icon: Icons.notes_rounded,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: PosButton(
                      label: 'SAVE PAYMENT',
                      icon: Icons.check_rounded,
                      color: AppColors.success,
                      height: 48,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        letterSpacing: 0.2,
                      ),
                      onPressed: _saving ? null : _save,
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
