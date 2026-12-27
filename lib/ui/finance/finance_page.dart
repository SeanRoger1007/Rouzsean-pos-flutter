import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/finance/finance_category.dart';
import '../../domain/finance/finance_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';

/// Port of `FinanceFragment`: EXPENSE / INCOME tabs, a monthly summary and a
/// grid of category tiles (tap = add transaction, long-press = delete,
/// "+ Custom" = new category).
class FinancePage extends StatefulWidget {
  const FinancePage({super.key});

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> with PosPageState {
  String _currentType = 'EXPENSE';
  List<FinanceCategory> _categories = [];
  double _monthTotal = 0;
  String _monthLabel = '';

  @override
  Future<void> reload() async {
    final token = beginLoad();
    final type = _currentType;
    try {
      final controller = FinanceController.instance;
      final categories = await controller.getCategories(type);
      final now = DateTimeStrategy.now();
      final startStr = DateTimeStrategy.getSQLDateFormat(
        DateTime.utc(now.year, now.month, 1),
      );
      final endStr = DateTimeStrategy.getSQLDateFormat(
        DateTime.utc(now.year, now.month + 1, 0),
      );
      var total = 0.0;
      try {
        total = await controller.getTotalAmountBetween(
          type,
          null,
          startStr,
          endStr,
        );
      } catch (_) {}
      final label = DateFormat('MMMM yyyy').format(now);
      if (!isCurrent(token)) return;
      setState(() {
        _categories = categories;
        _monthTotal = total;
        _monthLabel = label;
      });
    } catch (e) {
      debugPrint('Finance reload failed: $e');
    }
  }

  void _selectType(String type) {
    if (_currentType == type) return;
    setState(() {
      _currentType = type;
      _categories = [];
      _monthTotal = 0;
    });
    reload();
  }

  Future<void> _addCategory() async {
    final name = await showTextInputDialog(
      context,
      title: 'New Category',
      hint: 'Category Name',
      positiveLabel: 'Add',
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    await FinanceController.instance.addCategory(name.trim(), _currentType);
    if (mounted) reload();
  }

  Future<void> _confirmDeleteCategory(FinanceCategory category) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Category',
      message:
          "Are you sure you want to delete '${category.name}' and all its history?",
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await FinanceController.instance.deleteCategory(category.id);
    if (!mounted) return;
    reload();
    showToast(context, 'Category deleted');
    app.refreshAll();
  }

  void _showEntryDialog(FinanceCategory category) {
    showDialog<void>(
      context: context,
      builder: (_) =>
          _FinanceEntryDialog(category: category, type: _currentType),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final items = [..._categories, FinanceCategory(-2, 'Custom', _currentType)];
    final isExpense = _currentType == 'EXPENSE';
    final accent = isExpense ? AppColors.danger : AppColors.success;

    return Material(
      color: surface.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: PosSegmented<String>(
              height: 44,
              fontSize: 13,
              color: accent,
              gradient: isExpense ? AppGradients.red : AppGradients.green,
              items: const [
                PosSegment<String>(
                  'EXPENSE',
                  'EXPENSE',
                  icon: Icons.trending_down_rounded,
                ),
                PosSegment<String>(
                  'INCOME',
                  'INCOME',
                  icon: Icons.trending_up_rounded,
                ),
              ],
              value: _currentType,
              onChanged: _selectType,
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: isExpense ? AppGradients.red : AppGradients.green,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.3),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    isExpense
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isExpense ? 'EXPENSES THIS MONTH' : 'INCOME THIS MONTH',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _monthLabel,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          peso(_monthTotal),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded, size: 14, color: surface.faint),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tap a category to record • Long-press to delete',
                    style: TextStyle(color: surface.muted, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final usable = constraints.maxWidth - 24;
                final cellWidth = (usable - 30) / 4;
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: cellWidth / 108,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) =>
                      _categoryTile(surface, items[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(AppSurface surface, FinanceCategory cat) {
    final isCustom = cat.id == -2;
    final isExpense = _currentType == 'EXPENSE';
    final color = isCustom
        ? AppColors.indigo
        : (isExpense ? AppColors.rose : AppColors.emerald);
    final letter = isCustom
        ? '+'
        : (cat.name.isEmpty ? '' : cat.name.substring(0, 1).toUpperCase());
    final radius = BorderRadius.circular(18);

    return Material(
      color: surface.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: surface.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => isCustom ? _addCategory() : _showEntryDialog(cat),
        onLongPress: () => isCustom ? null : _confirmDeleteCategory(cat),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: isCustom
                      ? AppGradients.brand
                      : AppGradients.forColor(color),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: isCustom
                    ? const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 26,
                      )
                    : Text(
                        letter,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(height: 7),
              Text(
                cat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: surface.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FinanceEntryDialog extends StatefulWidget {
  const _FinanceEntryDialog({required this.category, required this.type});

  final FinanceCategory category;
  final String type;

  @override
  State<_FinanceEntryDialog> createState() => _FinanceEntryDialogState();
}

class _FinanceEntryDialogState extends State<_FinanceEntryDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  DateTime _calendar = DateTimeStrategy.now();
  int _accountIndex = 0;
  bool _busy = false;

  static const List<String> _accounts = ['Cash Register', 'GCash Balance'];

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_calendar.year, _calendar.month, _calendar.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(
      () => _calendar = DateTimeStrategy.calendarDate(
        picked.year,
        picked.month,
        picked.day,
      ),
    );
  }

  Future<void> _submit() async {
    if (_busy) return;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount.isNaN || amount.isInfinite || amount <= 0) {
      showToast(context, 'Invalid amount');
      return;
    }
    setState(() => _busy = true);
    try {
      final date = DateTimeStrategy.getSQLDateFormat(_calendar);
      final account = _accountIndex == 0 ? 'CASH' : 'GCASH';
      await FinanceController.instance.addTransaction(
        widget.category.id,
        amount,
        date,
        account,
        _notesController.text.trim(),
        widget.type,
      );
      if (!mounted) return;
      showToast(context, 'Transaction saved');
      context.read<AppState>().refreshAll();
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        showToast(context, 'Invalid amount');
        setState(() => _busy = false);
      }
    }
  }

  Widget _label(AppSurface surface, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: surface.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final isExpense = widget.type == 'EXPENSE';
    final accent = isExpense ? AppColors.danger : AppColors.success;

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
                    icon: isExpense
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded,
                    color: accent,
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
                          isExpense ? 'Add Expense' : 'Add Income',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: surface.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _label(surface, 'Enter Amount'),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: surface.tint(accent, 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Text(
                      '₱',
                      style: TextStyle(
                        color: accent,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _amountController,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: TextStyle(
                          color: surface.text,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          hintText: '0.00',
                          hintStyle: TextStyle(
                            color: surface.faint,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final dateField = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _label(surface, 'DATE'),
                      Material(
                        color: surface.field,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: surface.border),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _pickDate,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.calendar_month_rounded,
                                  size: 17,
                                  color: accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      DateTimeStrategy.formatDate(
                                        _calendar,
                                        'dd/MM/yyyy',
                                      ),
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: surface.text,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                  final accountField = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _label(surface, 'ACCOUNT'),
                      Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: surface.field,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: surface.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            isExpanded: true,
                            value: _accountIndex,
                            dropdownColor: surface.card,
                            style: TextStyle(
                              color: surface.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            iconEnabledColor: surface.muted,
                            items: [
                              for (var i = 0; i < _accounts.length; i++)
                                DropdownMenuItem<int>(
                                  value: i,
                                  child: Text(
                                    _accounts[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _accountIndex = value);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 300) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        dateField,
                        const SizedBox(height: 14),
                        accountField,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: dateField),
                      const SizedBox(width: 10),
                      Expanded(child: accountField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              _label(surface, 'NOTES'),
              TextField(
                controller: _notesController,
                style: TextStyle(color: surface.text, fontSize: 14),
                decoration: surface.inputDecoration(
                  hint: 'Notes',
                  icon: Icons.notes_rounded,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: PosButton(
                      label: isExpense ? 'ADD EXPENSE' : 'ADD INCOME',
                      icon: Icons.check_rounded,
                      color: accent,
                      height: 50,
                      onPressed: _busy ? null : _submit,
                      textStyle: const TextStyle(fontSize: 13.5),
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
