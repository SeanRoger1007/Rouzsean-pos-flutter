import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/capital/capital_controller.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/loading/loading_controller.dart';
import '../../domain/loading/loading_models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';

/// Port of `LoadingStationFragment`: e-loading providers (Globe, Smart, ...)
/// with wallet balance, SELL LOAD / RESTOCK actions and delete.
class LoadingStationPage extends StatefulWidget {
  const LoadingStationPage({super.key});

  @override
  State<LoadingStationPage> createState() => _LoadingStationPageState();
}

class _LoadingStationPageState extends State<LoadingStationPage>
    with PosPageState {
  List<LoadingCategory> _categories = [];

  static const List<Color> _providerPalette = [
    AppColors.cyan,
    AppColors.indigo,
    AppColors.emerald,
    AppColors.rose,
    AppColors.amber,
    AppColors.violet,
  ];

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final categories = await LoadingController.instance.getAllCategories();
      if (!isCurrent(token)) return;
      setState(() => _categories = categories);
    } catch (e) {
      debugPrint('LoadingStation reload failed: $e');
    }
  }

  Future<void> _addProvider() async {
    final name = await showTextInputDialog(
      context,
      title: 'Add Provider',
      hint: 'Provider Name (e.g. Globe)',
      positiveLabel: 'Add',
    );
    if (name == null || !mounted) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await LoadingController.instance.addCategory(trimmed);
    if (mounted) app.refreshAll();
  }

  Future<void> _confirmDelete(LoadingCategory cat) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Provider',
      message:
          'Are you sure you want to delete ${cat.name}? This will also delete all its promos and transaction history.',
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await LoadingController.instance.deleteCategory(cat.id);
    if (mounted) app.refreshAll();
  }

  Future<void> _showRestockDialog(LoadingCategory cat) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _LoadingRestockDialog(category: cat),
    );
    if (saved == true && mounted) app.refreshAll();
  }

  Future<void> _showLoadDialog(LoadingCategory cat) async {
    if (cat.balance <= 0) {
      await showMessageDialog(
        context,
        title: 'No Stock',
        message: 'You cannot load because ${cat.name} balance is 0.',
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _SellLoadDialog(category: cat),
    );
    if (mounted) app.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);

    return Material(
      color: surface.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconBadge(
                  icon: Icons.cell_tower_rounded,
                  color: AppColors.indigo,
                  size: 42,
                  radius: 13,
                  gradient: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Loading Providers',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: surface.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'E-load wallets & promos',
                        style: TextStyle(fontSize: 12, color: surface.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PosButton(
                  label: 'Add Provider',
                  icon: Icons.add_rounded,
                  color: AppColors.indigo,
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onPressed: _addProvider,
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _categories.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.cell_tower_rounded,
                              size: 52,
                              color: surface.faint,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No providers yet',
                              style: TextStyle(
                                color: surface.text,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap "Add Provider" to create a loading wallet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: surface.muted,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: _categories.length,
                      itemBuilder: (context, index) {
                        final cat = _categories[index];
                        final colorIndex =
                            cat.name.codeUnits.fold<int>(
                              0,
                              (sum, code) => sum + code,
                            ) %
                            _providerPalette.length;
                        return _providerCard(
                          surface,
                          cat,
                          _providerPalette[colorIndex],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _providerCard(AppSurface surface, LoadingCategory cat, Color accent) {
    final String balanceText;
    final Color balanceColor;
    if (cat.balance <= 0) {
      balanceText = 'NO STOCK';
      balanceColor = AppColors.danger;
    } else if (cat.balance < 100) {
      balanceText = peso(cat.balance);
      balanceColor = AppColors.amber;
    } else {
      balanceText = peso(cat.balance);
      balanceColor = AppColors.success;
    }
    final initial = cat.name.isEmpty
        ? '?'
        : cat.name.substring(0, 1).toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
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
                  gradient: AppGradients.forColor(accent),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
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
                      cat.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: surface.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 12,
                          color: surface.faint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Wallet balance',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      balanceText,
                      style: TextStyle(
                        fontSize: cat.balance <= 0 ? 15 : 19,
                        fontWeight: FontWeight.w800,
                        color: balanceColor,
                        letterSpacing: cat.balance <= 0 ? 0.5 : 0,
                      ),
                    ),
                  ),
                  if (cat.balance > 0 && cat.balance < 100)
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: PillChip(
                        label: 'LOW',
                        color: AppColors.amber,
                        fontSize: 8.5,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'Delete provider',
                child: Material(
                  color: surface.tint(AppColors.danger, 0.12),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _confirmDelete(cat),
                    child: const Padding(
                      padding: EdgeInsets.all(7),
                      child: Icon(
                        Icons.close_rounded,
                        size: 17,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PosButton(
                  label: 'SELL LOAD',
                  icon: Icons.sim_card_rounded,
                  color: AppColors.cyan,
                  height: 46,
                  onPressed: () => _showLoadDialog(cat),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PosButton(
                  label: 'RESTOCK',
                  icon: Icons.add_card_rounded,
                  color: AppColors.success,
                  height: 46,
                  onPressed: () => _showRestockDialog(cat),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _dialogLabel(AppSurface surface, String text, {bool bold = true}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        letterSpacing: bold ? 0.3 : 0,
        color: surface.muted,
      ),
    ),
  );
}

/// Shared dialog frame for the loading dialogs (icon header + content + actions).
class _LoadingDialogFrame extends StatelessWidget {
  const _LoadingDialogFrame({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.child,
    required this.actions,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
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
                  IconBadge(
                    icon: icon,
                    color: color,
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
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: surface.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              child,
              const SizedBox(height: 20),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}

Widget _cancelButton(AppSurface surface, VoidCallback? onPressed) {
  return Expanded(
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: surface.muted,
        side: BorderSide(color: surface.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: const Text('Cancel'),
    ),
  );
}

/// "Restock NAME" dialog.
class _LoadingRestockDialog extends StatefulWidget {
  const _LoadingRestockDialog({required this.category});

  final LoadingCategory category;

  @override
  State<_LoadingRestockDialog> createState() => _LoadingRestockDialogState();
}

class _LoadingRestockDialogState extends State<_LoadingRestockDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _paidController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amountController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  Future<void> _logLoadingRestockExpense(
    String providerName,
    double paid,
  ) async {
    final finance = FinanceController.instance;
    final catId = await finance.findOrCreateCategory('Inventory', 'EXPENSE');
    if (catId != -1) {
      await finance.addTransaction(
        catId,
        paid,
        DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
        'CASH',
        'Loading Restock: $providerName',
        'EXPENSE',
      );
    }
  }

  Future<void> _restock() async {
    if (_busy) return;
    final amount = double.tryParse(_amountController.text.trim());
    final paid = double.tryParse(_paidController.text.trim());
    if (amount == null ||
        paid == null ||
        amount.isNaN ||
        paid.isNaN ||
        amount <= 0 ||
        paid < 0) {
      showToast(context, 'Invalid input');
      return;
    }
    setState(() => _busy = true);
    try {
      await LoadingController.instance.restock(widget.category, amount, paid);
      await _logLoadingRestockExpense(widget.category.name, paid);
      if (!mounted) return;
      showToast(context, 'Restocked successfully');
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        showToast(context, 'Invalid input');
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return _LoadingDialogFrame(
      icon: Icons.add_card_rounded,
      color: AppColors.success,
      title: 'Restock ${widget.category.name}',
      subtitle: 'Adds to the wallet balance and logs the payment as an expense',
      actions: Row(
        children: [
          _cancelButton(
            surface,
            _busy ? null : () => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PosButton(
              label: 'Restock',
              icon: Icons.check_rounded,
              color: AppColors.success,
              height: 48,
              onPressed: _busy ? null : _restock,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dialogLabel(surface, 'Amount to Add to Balance'),
          TextField(
            controller: _amountController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              color: surface.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            decoration: surface.inputDecoration(
              hint: '0.00',
              icon: Icons.account_balance_wallet_rounded,
            ),
          ),
          const SizedBox(height: 14),
          _dialogLabel(surface, 'Total Paid (Expense)'),
          TextField(
            controller: _paidController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              color: surface.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            decoration: surface.inputDecoration(
              hint: '0.00',
              icon: Icons.payments_rounded,
            ),
            onSubmitted: (_) => _restock(),
          ),
        ],
      ),
    );
  }
}

/// "Sell Load - NAME" dialog.
class _SellLoadDialog extends StatefulWidget {
  const _SellLoadDialog({required this.category});

  final LoadingCategory category;

  @override
  State<_SellLoadDialog> createState() => _SellLoadDialogState();
}

class _SellLoadDialogState extends State<_SellLoadDialog> {
  final TextEditingController _deductController = TextEditingController();
  final TextEditingController _sellController = TextEditingController();
  List<LoadingSubCategory> _promos = [];
  int _selectedPromoIndex = 0;
  int _paymentIndex = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadPromos();
  }

  @override
  void dispose() {
    _deductController.dispose();
    _sellController.dispose();
    super.dispose();
  }

  Future<void> _loadPromos({int resetSelectionTo = 0}) async {
    try {
      final promos = await LoadingController.instance.getSubCategories(
        widget.category.id,
      );
      if (!mounted) return;
      setState(() {
        _promos = promos;
        _selectedPromoIndex = resetSelectionTo > promos.length
            ? 0
            : resetSelectionTo;
      });
    } catch (_) {}
  }

  Future<void> _addPromo() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddPromoDialog(category: widget.category),
    );
    if (added == true) await _loadPromos();
  }

  Future<void> _deletePromo() async {
    final pos = _selectedPromoIndex;
    if (pos <= 0 || pos > _promos.length) return;
    await LoadingController.instance.deleteSubCategory(_promos[pos - 1].id);
    await _loadPromos();
  }

  Future<void> _sell() async {
    if (_busy) return;
    final pos = _selectedPromoIndex;
    double deduct;
    double sell;
    LoadingSubCategory? sub;
    if (pos > 0 && pos <= _promos.length) {
      sub = _promos[pos - 1];
      deduct = sub.cost;
      sell = sub.price;
    } else {
      final d = double.tryParse(_deductController.text.trim());
      final s = double.tryParse(_sellController.text.trim());
      if (d == null || s == null || d.isNaN || s.isNaN || d <= 0 || s < 0) {
        showToast(context, 'Invalid custom input');
        return;
      }
      deduct = d;
      sell = s;
    }

    final paymentMethod = _paymentIndex == 0 ? 'CASH' : 'GCASH';
    setState(() => _busy = true);
    try {
      final ok = await LoadingController.instance.sell(
        widget.category,
        sub,
        deduct,
        sell,
        paymentMethod,
      );
      if (!mounted) return;
      if (ok) {
        final capital = CapitalController.instance;
        if (paymentMethod == 'CASH') {
          await capital.setStoreCash(await capital.getStoreCash() + sell);
        } else {
          await capital.setGcashBalance(await capital.getGcashBalance() + sell);
        }
        if (!mounted) return;
        showToast(context, 'Load sold successfully');
        context.read<AppState>().refreshAll();
        Navigator.of(context).pop();
      } else {
        showToast(context, 'Insufficient balance!');
        setState(() => _busy = false);
      }
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _promoButton(AppSurface surface, String label, VoidCallback onTap) {
    return Material(
      color: surface.tint(AppColors.indigo, 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: surface.isDark
                    ? const Color(0xFFA5B4FC)
                    : AppColors.indigo,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dropdown(
    AppSurface surface, {
    required int value,
    required List<String> items,
    required ValueChanged<int?> onChanged,
  }) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surface.field,
        border: Border.all(color: surface.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          value: value,
          dropdownColor: surface.card,
          style: TextStyle(
            color: surface.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: surface.muted,
          items: [
            for (var i = 0; i < items.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: Text(items[i], overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final promoItems = [
      'Select Promo',
      for (final p in _promos) '${p.name} (₱${p.price})',
    ];
    final selectedPromo = _selectedPromoIndex <= _promos.length
        ? _selectedPromoIndex
        : 0;

    return _LoadingDialogFrame(
      icon: Icons.sim_card_rounded,
      color: AppColors.cyan,
      title: 'Sell Load - ${widget.category.name}',
      subtitle: 'Wallet balance: ${peso(widget.category.balance)}',
      actions: Row(
        children: [
          _cancelButton(
            surface,
            _busy ? null : () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PosButton(
              label: 'Sell',
              icon: Icons.check_rounded,
              color: AppColors.cyan,
              height: 48,
              onPressed: _busy ? null : _sell,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dialogLabel(surface, 'Select Promo / Sub-Category'),
          Row(
            children: [
              Expanded(
                child: _dropdown(
                  surface,
                  value: selectedPromo,
                  items: promoItems,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedPromoIndex = value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              _promoButton(surface, '+', _addPromo),
              const SizedBox(width: 6),
              _promoButton(surface, '-', _deletePromo),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                Expanded(child: Divider(height: 1, color: surface.border)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'OR Enter Custom Amount',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                ),
                Expanded(child: Divider(height: 1, color: surface.border)),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _dialogLabel(surface, 'Deduct from Balance', bold: false),
                    TextField(
                      controller: _deductController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(color: surface.text, fontSize: 15),
                      decoration: surface.inputDecoration(
                        hint: '0.00',
                        dense: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _dialogLabel(surface, 'Selling Price', bold: false),
                    TextField(
                      controller: _sellController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(color: surface.text, fontSize: 15),
                      decoration: surface.inputDecoration(
                        hint: '0.00',
                        dense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _dialogLabel(surface, 'Payment Method'),
          PosSegmented<int>(
            height: 42,
            fontSize: 12.5,
            items: const [
              PosSegment<int>(0, 'CASH', icon: Icons.payments_rounded),
              PosSegment<int>(
                1,
                'GCASH',
                icon: Icons.account_balance_wallet_rounded,
              ),
            ],
            value: _paymentIndex,
            onChanged: (value) => setState(() => _paymentIndex = value),
          ),
        ],
      ),
    );
  }
}

/// "Add Promo for NAME" dialog.
class _AddPromoDialog extends StatefulWidget {
  const _AddPromoDialog({required this.category});

  final LoadingCategory category;

  @override
  State<_AddPromoDialog> createState() => _AddPromoDialogState();
}

class _AddPromoDialogState extends State<_AddPromoDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _costController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    final cost = double.tryParse(_costController.text.trim());
    final price = double.tryParse(_priceController.text.trim());
    if (name.isEmpty ||
        cost == null ||
        price == null ||
        cost.isNaN ||
        price.isNaN ||
        cost < 0 ||
        price < 0) {
      showToast(context, 'Invalid input');
      return;
    }
    setState(() => _busy = true);
    try {
      await LoadingController.instance.addSubCategory(
        widget.category.id,
        name,
        cost,
        price,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        showToast(context, 'Invalid input');
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return _LoadingDialogFrame(
      icon: Icons.local_offer_rounded,
      color: AppColors.violet,
      title: 'Add Promo for ${widget.category.name}',
      subtitle: 'Save a promo with its cost and selling price',
      actions: Row(
        children: [
          _cancelButton(
            surface,
            _busy ? null : () => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PosButton(
              label: 'Add',
              icon: Icons.check_rounded,
              color: AppColors.violet,
              height: 48,
              onPressed: _busy ? null : _add,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dialogLabel(surface, 'Promo Name (e.g. Go99)'),
          TextField(
            controller: _nameController,
            autofocus: true,
            style: TextStyle(color: surface.text, fontSize: 15),
            decoration: surface.inputDecoration(
              hint: 'Go99',
              icon: Icons.local_offer_rounded,
            ),
          ),
          const SizedBox(height: 14),
          _dialogLabel(surface, 'Cost to Deduct from Balance'),
          TextField(
            controller: _costController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(color: surface.text, fontSize: 15),
            decoration: surface.inputDecoration(
              hint: '99.00',
              icon: Icons.remove_circle_outline_rounded,
            ),
          ),
          const SizedBox(height: 14),
          _dialogLabel(surface, 'Price to Sell to Customer'),
          TextField(
            controller: _priceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(color: surface.text, fontSize: 15),
            decoration: surface.inputDecoration(
              hint: '102.00',
              icon: Icons.sell_rounded,
            ),
            onSubmitted: (_) => _add(),
          ),
        ],
      ),
    );
  }
}
