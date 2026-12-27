import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../domain/inventory/category.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../domain/security/pin_controller.dart';
import '../scan_page.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';
import '../widgets/product_image.dart';
import 'add_product_dialog.dart';
import 'product_detail_page.dart';
import 'restock_dialog.dart';
import 'stock_adjustment_dialog.dart';
import 'stock_adjustments_page.dart';

enum _InventoryViewMode { allItems, categories }

class _CategoryGroup {
  _CategoryGroup(this.category, this.products);
  final Category? category;
  final List<Product> products;

  String get name => category?.name ?? 'No Category';
}

/// Port of `InventoryFragment`: search + barcode scan, ALL ITEMS / CATEGORIES
/// toggle, grouped product list with stock warnings, delete / restock /
/// detail actions and the "Add New Product" button.
class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> with PosPageState {
  final TextEditingController _searchController = TextEditingController();
  _InventoryViewMode _mode = _InventoryViewMode.categories;
  List<Product> _products = [];
  List<Category> _categories = [];
  Map<int, double> _stockById = {};
  Map<int, double> _latestCostById = {};
  bool _loaded = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    final search = _searchController.text;
    try {
      final catalog = Inventory.instance.productCatalog;
      final stockApi = Inventory.instance.stock;

      List<Product> products;
      if (search.isEmpty) {
        products = await catalog.getAllProduct();
      } else {
        products = await catalog.searchProduct(search);
        final query = search.toLowerCase();
        products.sort((a, b) {
          final b1 = a.name.toLowerCase().startsWith(query);
          final b2 = b.name.toLowerCase().startsWith(query);
          if (b1 && !b2) return -1;
          if (!b1 && b2) return 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      }

      final categories = await catalog.getAllCategories();
      final stockMap = <int, double>{};
      final costMap = <int, double>{};
      for (final p in products) {
        stockMap[p.id] = await stockApi.getStockSumDoubleById(p.id);
        final lots = await stockApi.getProductLotByProductId(p.id);
        costMap[p.id] = lots.isNotEmpty ? lots.last.unitCost : 0.0;
      }

      if (!isCurrent(token)) return;
      setState(() {
        _products = products;
        _categories = categories;
        _stockById = stockMap;
        _latestCostById = costMap;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('InventoryPage reload failed: $e');
    }
  }

  double _stockOf(int id) => _stockById[id] ?? 0.0;
  double _costOf(int id) => _latestCostById[id] ?? 0.0;

  Future<void> _scan() async {
    final result = await ScanPage.scan(context);
    if (result == null || result.isEmpty || !mounted) return;
    _searchController.text = result;
    setState(() {});
    reload();
  }

  Future<void> _confirmDeleteCategory(Category category) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Category',
      message: "Are you sure you want to delete '${category.name}'?",
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    try {
      await Inventory.instance.productCatalog.deleteCategory(category.id);
      if (!mounted) return;
      showToast(context, 'Category deleted');
      app.refreshAll();
    } catch (_) {}
  }

  Future<void> _confirmDeleteProduct(Product product) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove Product',
      message:
          "Are you sure you want to completely remove '${product.name}' and all its history?",
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    try {
      await Inventory.instance.productCatalog.removeProductCompletely(product);
      if (!mounted) return;
      showToast(context, 'Product removed completely');
      app.refreshAll();
    } catch (_) {}
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const StockAdjustmentsPage()),
    );
    if (mounted) reload();
  }

  Future<void> _showProductOptions(Product product) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final surface = AppSurface.of(ctx);
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    product.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choose an action',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: surface.muted),
                  ),
                  const SizedBox(height: 16),
                  _actionTile(
                    ctx,
                    icon: Icons.info_rounded,
                    color: AppColors.indigo,
                    title: 'Product Detail',
                    subtitle: 'View and edit product information',
                    onTap: () => Navigator.of(ctx).pop('detail'),
                  ),
                  const SizedBox(height: 8),
                  _actionTile(
                    ctx,
                    icon: Icons.inventory_rounded,
                    color: AppColors.success,
                    title: 'Restock',
                    subtitle: 'Add stock with a purchase cost',
                    onTap: () => Navigator.of(ctx).pop('restock'),
                  ),
                  const SizedBox(height: 8),
                  _actionTile(
                    ctx,
                    icon: Icons.tune_rounded,
                    color: AppColors.danger,
                    title: 'Stock Adjustment',
                    subtitle: 'Write off or correct stock without a sale',
                    onTap: () => Navigator.of(ctx).pop('adjust'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      foregroundColor: surface.muted,
                      side: BorderSide(color: surface.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'restock') {
      await showRestockDialog(context, product);
      if (mounted) reload();
    } else if (action == 'adjust') {
      if (!await requirePin(context, PinAction.stockAdjust)) return;
      if (!mounted) return;
      await showStockAdjustmentDialog(context, product);
      if (mounted) reload();
    } else if (action == 'detail') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProductDetailPage(productId: product.id),
        ),
      );
      if (mounted) reload();
    }
  }

  Widget _actionTile(
    BuildContext ctx, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final surface = AppSurface.of(ctx);
    final radius = BorderRadius.circular(14);
    return Material(
      color: surface.tint(color, 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: color.withValues(alpha: 0.28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              IconBadge(
                icon: icon,
                color: color,
                size: 38,
                radius: 11,
                gradient: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: surface.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: TextStyle(color: surface.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: surface.faint, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);

    final validCatIds = _categories.map((c) => c.id).toSet();
    final groups = <_CategoryGroup>[];
    for (final cat in _categories) {
      groups.add(
        _CategoryGroup(
          cat,
          _products.where((p) => p.categoryId == cat.id).toList(),
        ),
      );
    }
    final noCat = _products
        .where((p) => !validCatIds.contains(p.categoryId))
        .toList();
    if (noCat.isNotEmpty) groups.add(_CategoryGroup(null, noCat));
    groups.sort((a, b) {
      if (a.category == null) return 1;
      if (b.category == null) return -1;
      return a.category!.name.toLowerCase().compareTo(
        b.category!.name.toLowerCase(),
      );
    });

    return Material(
      color: surface.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) {
                      setState(() {});
                      reload();
                    },
                    style: TextStyle(color: surface.text, fontSize: 14),
                    decoration: surface
                        .inputDecoration(
                          hint: 'Enter name or barcode',
                          icon: Icons.search_rounded,
                          dense: true,
                        )
                        .copyWith(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                          suffixIcon: _searchController.text.isEmpty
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
                                    setState(() {});
                                    reload();
                                  },
                                ),
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                PosButton(
                  label: 'Scan',
                  icon: Icons.qr_code_scanner_rounded,
                  color: AppColors.cyan,
                  height: 48,
                  onPressed: _scan,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: _modeTile(
                    surface,
                    'ALL ITEMS',
                    '${_products.length}',
                    AppColors.indigo,
                    Icons.inventory_2_rounded,
                    _InventoryViewMode.allItems,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _modeTile(
                    surface,
                    'CATEGORIES',
                    '${_categories.length}',
                    AppColors.success,
                    Icons.category_rounded,
                    _InventoryViewMode.categories,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: !_loaded
                ? const Center(child: CircularProgressIndicator())
                : _mode == _InventoryViewMode.categories
                ? _buildCategories(surface, groups)
                : _buildFlat(surface),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: PosButton(
                    label: 'Add New Product',
                    icon: Icons.add_rounded,
                    color: AppColors.success,
                    height: 52,
                    width: double.infinity,
                    onPressed: () => showAddProductDialog(context),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                ),
                const SizedBox(width: 10),
                Tooltip(
                  message: 'Stock adjustments',
                  child: Material(
                    color: surface.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: surface.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _openHistory,
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          Icons.history_rounded,
                          color: surface.isDark
                              ? const Color(0xFFFBBF24)
                              : AppColors.amber,
                        ),
                      ),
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

  Widget _modeTile(
    AppSurface surface,
    String label,
    String count,
    Color color,
    IconData icon,
    _InventoryViewMode mode,
  ) {
    final selected = _mode == mode;
    final radius = BorderRadius.circular(16);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: selected ? AppGradients.forColor(color) : null,
        color: selected ? null : surface.card,
        borderRadius: radius,
        border: Border.all(
          color: selected ? Colors.transparent : surface.border,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ]
            : surface.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () {
            if (_mode == mode) return;
            setState(() => _mode = mode);
            reload();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.2)
                        : surface.tint(color, 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: selected ? Colors.white : color,
                  ),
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
                            color: selected
                                ? Colors.white.withValues(alpha: 0.9)
                                : surface.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        count,
                        style: TextStyle(
                          color: selected ? Colors.white : surface.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: Colors.white.withValues(alpha: 0.9),
                    size: 18,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategories(AppSurface surface, List<_CategoryGroup> groups) {
    final children = <Widget>[];
    if (groups.isEmpty && _searchController.text.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: _emptyState(
            surface,
            'No products yet',
            'Tap "Add New Product" to start your inventory.',
          ),
        ),
      );
    } else {
      for (final group in groups) {
        children.add(_groupHeader(surface, group));
        for (final product in group.products) {
          children.add(_productRow(surface, product));
        }
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
      children: children,
    );
  }

  Widget _buildFlat(AppSurface surface) {
    if (_products.isEmpty) {
      return _emptyState(
        surface,
        'No products found',
        'Try a different search term or barcode.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
      itemCount: _products.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _productRow(surface, _products[index]),
    );
  }

  Widget _emptyState(AppSurface surface, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2_rounded, size: 52, color: surface.faint),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                color: surface.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: surface.muted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  Color _readable(AppSurface surface, Color color) {
    final hsl = HSLColor.fromColor(color);
    if (surface.isDark) {
      return hsl
          .withLightness(math.max(0.62, math.min(0.78, hsl.lightness)))
          .toColor();
    }
    return hsl.withLightness(math.min(hsl.lightness, 0.42)).toColor();
  }

  Widget _groupHeader(AppSurface surface, _CategoryGroup group) {
    final category = group.category;
    final color = category != null
        ? parseHexColor(category.color, fallback: AppColors.indigo)
        : AppColors.slate500;
    final icon = category?.icon ?? '';
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [surface.tint(color, 0.22), surface.tint(color, 0.05)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          IconBadge(
            emoji: icon.isNotEmpty ? icon : null,
            icon: icon.isEmpty ? Icons.folder_rounded : null,
            color: color,
            size: 36,
            radius: 11,
            gradient: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              group.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: surface.text,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: surface.tint(color, 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${group.products.length} items',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _readable(surface, color),
              ),
            ),
          ),
          if (category != null) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Delete category',
              child: Material(
                color: surface.tint(AppColors.danger, 0.12),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _confirmDeleteCategory(category),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _productRow(AppSurface surface, Product product) {
    final stockQty = _stockOf(product.id);
    final latestCost = _costOf(product.id);
    final ppp = product.piecesPerPack > 0 ? product.piecesPerPack : 1;

    String? stockText;
    String? alertText;
    var stockColor = AppColors.cyan;
    if (stockQty <= 0) {
      alertText = '⚠️ (NO STOCK!)';
    } else {
      if (product.isPack) {
        final tp = (stockQty * ppp).round();
        stockText = '${tp ~/ ppp} Pk, ${tp % ppp} Pc';
      } else {
        stockText = 'Qty: ${stockQty.toInt()}';
      }
      if (stockQty < product.lowStockThreshold) {
        stockColor = AppColors.amber;
        alertText = '⚠️ (LOW STOCK!)';
      }
    }

    return SoftCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      radius: 16,
      onTap: () => _showProductOptions(product),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 58,
              height: 58,
              child: ProductImage(imagePath: product.imagePath),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: surface.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      peso(product.unitPrice),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: surface.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PillChip(
                      label: 'Cost ${peso(latestCost)}',
                      color: AppColors.pink,
                      icon: Icons.sell_rounded,
                      fontSize: 10,
                    ),
                    if (stockText != null)
                      PillChip(
                        label: stockText,
                        color: stockColor,
                        icon: Icons.warehouse_rounded,
                        fontSize: 10,
                      ),
                    if (alertText != null)
                      PillChip(
                        label: alertText,
                        color: AppColors.danger,
                        fontSize: 9.5,
                        filled: true,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Total: ${peso(latestCost * stockQty)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: surface.isDark
                        ? const Color(0xFF6EE7B7)
                        : AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _rowAction(
                surface,
                icon: Icons.delete_outline_rounded,
                color: AppColors.danger,
                tooltip: 'Remove product',
                onTap: () => _confirmDeleteProduct(product),
              ),
              const SizedBox(height: 4),
              _rowAction(
                surface,
                icon: Icons.edit_rounded,
                color: AppColors.indigo,
                tooltip: 'Product options',
                onTap: () => _showProductOptions(product),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rowAction(
    AppSurface surface, {
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: surface.tint(color, 0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}
