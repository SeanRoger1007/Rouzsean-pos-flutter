import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/capital/capital_controller.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../domain/loading/loading_controller.dart';
import '../../domain/loading/loading_models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';

/// Port of `OwnerConsumptionFragment` ("Rouzsean Use"): take products,
/// personal e-loading and money withdrawal, all recorded as OWNER_USE
/// expenses with the note format `[TYPE] [QTY] | Description`.
class OwnerConsumptionPage extends StatefulWidget {
  const OwnerConsumptionPage({super.key});

  @override
  State<OwnerConsumptionPage> createState() => _OwnerConsumptionPageState();
}

class _OwnerConsumptionPageState extends State<OwnerConsumptionPage>
    with PosPageState {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _loadingAmountController =
      TextEditingController();
  final TextEditingController _withdrawAmountController =
      TextEditingController();
  final Map<int, TextEditingController> _qtyControllers = {};

  List<Product> _allProducts = [];
  Map<int, double> _stockById = {};
  List<LoadingCategory> _loadingCategories = [];
  int _loadingProviderIndex = 0;
  int _accountIndex = 0;
  String _search = '';
  bool _busy = false;

  static const List<String> _accounts = ['Cash Register', 'GCash Balance'];

  @override
  void dispose() {
    _searchController.dispose();
    _loadingAmountController.dispose();
    _withdrawAmountController.dispose();
    for (final controller in _qtyControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final inventory = Inventory.instance;
      final allProducts = await inventory.productCatalog.getAllProduct();
      final loadingCategories = await LoadingController.instance
          .getAllCategories();
      final stockMap = <int, double>{};
      for (final p in allProducts) {
        stockMap[p.id] = await inventory.stock.getStockSumDoubleById(p.id);
      }
      if (!isCurrent(token)) return;
      setState(() {
        _allProducts = allProducts;
        _stockById = stockMap;
        _loadingCategories = loadingCategories;
        if (_loadingProviderIndex > loadingCategories.length) {
          _loadingProviderIndex = 0;
        }
      });
    } catch (e) {
      debugPrint('OwnerConsumption reload failed: $e');
    }
  }

  Future<double> _averageCost(int productId) async {
    final lots = await Inventory.instance.stock.getProductLotByProductId(
      productId,
    );
    if (lots.isEmpty) return 0;
    var totalCost = 0.0;
    var totalQty = 0.0;
    for (final lot in lots) {
      totalCost += lot.unitCost * lot.quantity;
      totalQty += lot.quantity;
    }
    return totalQty > 0 ? totalCost / totalQty : 0;
  }

  Future<void> _logOwnerTransaction(
    double amount,
    String description,
    String account,
    String useType,
    int qty,
  ) async {
    final finance = FinanceController.instance;
    final catId = await finance.findOrCreateCategory('OWNER_USE', 'EXPENSE');
    final note = '[$useType] [$qty] | $description';
    await finance.addTransaction(
      catId,
      amount,
      DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
      account,
      note,
      'EXPENSE',
    );
  }

  Future<void> _processAllSelections() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final report = <String>[];
      var somethingProcessed = false;
      final inventory = Inventory.instance;

      // 1. Products
      for (final product in _allProducts) {
        final controller = _qtyControllers[product.id];
        if (controller == null) continue;
        final qtyStr = controller.text.trim();
        if (qtyStr.isEmpty) continue;
        final qty = int.tryParse(qtyStr);
        if (qty == null || qty <= 0) continue;

        final currentStock = await inventory.stock.getStockSumDoubleById(
          product.id,
        );
        if (qty > currentStock) {
          if (mounted) {
            showToast(context, '${product.name} has insufficient stock');
          }
          continue;
        }

        await inventory.stock.updateStockSum(product.id, -qty.toDouble());
        final totalCost = await _averageCost(product.id) * qty;
        await _logOwnerTransaction(
          totalCost,
          product.name,
          'CASH',
          'PRODUCT_USE',
          qty,
        );
        somethingProcessed = true;
        report.add('Took ${qty}x ${product.name}\n');
      }

      // 2. Personal e-loading
      final loadingAmountStr = _loadingAmountController.text.trim();
      if (_loadingProviderIndex > 0 &&
          _loadingProviderIndex <= _loadingCategories.length &&
          loadingAmountStr.isNotEmpty) {
        final amount = double.tryParse(loadingAmountStr);
        if (amount != null && amount > 0) {
          final cat = _loadingCategories[_loadingProviderIndex - 1];
          if (cat.balance >= amount) {
            final ok = await LoadingController.instance.sell(
              cat,
              null,
              amount,
              0.0,
              'n/a',
            );
            if (ok) {
              await _logOwnerTransaction(
                amount,
                '${cat.name} Load',
                'GCASH',
                'LOADING_USE',
                0,
              );
              somethingProcessed = true;
              report.add('Used ${peso(amount)} from ${cat.name} balance\n');
            }
          } else {
            if (mounted) {
              showToast(context, 'Insufficient balance in ${cat.name}');
            }
          }
        }
      }

      // 3. Money withdrawal
      final withdrawStr = _withdrawAmountController.text.trim();
      if (withdrawStr.isNotEmpty) {
        final amount = double.tryParse(withdrawStr);
        if (amount != null && amount > 0) {
          final account = _accountIndex == 0 ? 'CASH' : 'GCASH';
          final capital = CapitalController.instance;
          final available = account == 'CASH'
              ? await capital.getStoreCash()
              : await capital.getGcashBalance();
          if (available >= amount) {
            // The balance is deducted once by addTransaction inside
            // _logOwnerTransaction (the original deducted it here as well).
            await _logOwnerTransaction(
              amount,
              'Withdrawal',
              account,
              'MONEY_USE',
              0,
            );
            somethingProcessed = true;
            report.add('Withdrew ${peso(amount)} from $account\n');
          } else {
            if (mounted) showToast(context, 'Insufficient funds in $account');
          }
        }
      }

      if (!mounted) return;
      if (somethingProcessed) {
        showToast(context, 'Owner use recorded:\n${report.join()}', long: true);
        for (final controller in _qtyControllers.values) {
          controller.clear();
        }
        _withdrawAmountController.clear();
        _loadingAmountController.clear();
        setState(() => _loadingProviderIndex = 0);
        await reload();
        if (mounted) context.read<AppState>().refreshAll();
      } else {
        showToast(context, 'Nothing to record');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);

    final keyword = _search.toLowerCase();
    final filtered = _allProducts
        .where((p) => keyword.isEmpty || p.name.toLowerCase().contains(keyword))
        .toList();

    return Material(
      color: surface.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(surface),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _productsCard(surface, filtered),
                  const SizedBox(height: 12),
                  _loadingCard(surface),
                  const SizedBox(height: 12),
                  _withdrawCard(surface),
                ],
              ),
            ),
          ),
          _bottomBar(surface),
        ],
      ),
    );
  }

  Widget _header(AppSurface surface) {
    return Container(
      decoration: const BoxDecoration(
        gradient: AppGradients.brand,
        boxShadow: [
          BoxShadow(
            color: Color(0x331E1B4B),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ROUZSEAN USE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'Owner consumption & cash outs',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _search = value),
            style: TextStyle(fontSize: 14, color: surface.text),
            decoration: surface
                .inputDecoration(
                  hint: 'Search products to take...',
                  icon: Icons.search_rounded,
                  dense: true,
                )
                .copyWith(
                  fillColor: surface.card,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _search.isEmpty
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
                            setState(() => _search = '');
                          },
                        ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    AppSurface surface, {
    required IconData icon,
    required Color color,
    required String title,
  }) {
    return Row(
      children: [
        IconBadge(icon: icon, color: color, size: 32, radius: 10),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: surface.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ],
    );
  }

  Widget _productsCard(AppSurface surface, List<Product> filtered) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(
            surface,
            icon: Icons.inventory_2_rounded,
            color: AppColors.indigo,
            title: 'SELECT PRODUCTS',
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No products match your search.',
                textAlign: TextAlign.center,
                style: TextStyle(color: surface.muted, fontSize: 13),
              ),
            )
          else
            for (final product in filtered) _productRow(surface, product),
        ],
      ),
    );
  }

  Widget _loadingCard(AppSurface surface) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(
            surface,
            icon: Icons.sim_card_rounded,
            color: AppColors.cyan,
            title: 'PERSONAL E-LOADING',
          ),
          const SizedBox(height: 10),
          _styledDropdown<int>(
            surface,
            value: _loadingProviderIndex,
            items: [
              const DropdownMenuItem<int>(
                value: 0,
                child: Text('-- Select Provider --'),
              ),
              for (var i = 0; i < _loadingCategories.length; i++)
                DropdownMenuItem<int>(
                  value: i + 1,
                  child: Text(
                    '${_loadingCategories[i].name} (${peso(_loadingCategories[i].balance)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _loadingProviderIndex = value);
              }
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _loadingAmountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 14, color: surface.text),
            decoration: surface.inputDecoration(
              hint: 'Amount to deduct (₱)',
              icon: Icons.account_balance_wallet_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _withdrawCard(AppSurface surface) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(
            surface,
            icon: Icons.payments_rounded,
            color: AppColors.amber,
            title: 'MONEY WITHDRAWAL',
          ),
          const SizedBox(height: 10),
          _styledDropdown<int>(
            surface,
            value: _accountIndex,
            items: [
              for (var i = 0; i < _accounts.length; i++)
                DropdownMenuItem<int>(value: i, child: Text(_accounts[i])),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _accountIndex = value);
              }
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _withdrawAmountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 14, color: surface.text),
            decoration: surface.inputDecoration(
              hint: 'Amount to withdraw (₱)',
              icon: Icons.money_rounded,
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
            label: 'CONFIRM SELECTION',
            icon: Icons.check_circle_rounded,
            color: AppColors.indigo,
            height: 54,
            width: double.infinity,
            onPressed: _busy ? null : _processAllSelections,
            textStyle: const TextStyle(fontSize: 15, letterSpacing: 0.6),
          ),
        ),
      ),
    );
  }

  Widget _productRow(AppSurface surface, Product product) {
    final controller = _qtyControllers.putIfAbsent(
      product.id,
      () => TextEditingController(),
    );
    final stock = (_stockById[product.id] ?? 0).toInt();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surface.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: surface.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Stock: $stock',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: stock > 0 ? surface.muted : AppColors.danger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 100,
            height: 40,
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: surface.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: surface.border),
            ),
            child: Row(
              children: [
                Text(
                  'QTY:',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: surface.muted,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: surface.text,
                    ),
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: TextStyle(fontSize: 14, color: surface.faint),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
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

  Widget _styledDropdown<T>(
    AppSurface surface, {
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surface.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surface.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          isExpanded: true,
          value: value,
          dropdownColor: surface.card,
          style: TextStyle(
            color: surface.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: surface.muted,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
