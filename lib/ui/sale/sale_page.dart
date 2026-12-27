import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/formatters.dart';
import '../../domain/inventory/category.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/line_item.dart';
import '../../domain/inventory/product.dart';
import '../../domain/sale/register.dart';
import '../inventory/add_product_dialog.dart';
import '../scan_page.dart';
import '../theme.dart';
import '../widgets/active_page_scope.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';
import '../widgets/product_image.dart';
import 'checkout_page.dart';

/// Point-of-sale product grid (port of `SaleFragment`): search + barcode
/// scan, products grouped by category with a quantity badge, pack/piece
/// selection, long-press editing, clear cart and the "Go To Counter" bar.
class SalePage extends StatefulWidget {
  const SalePage({super.key});

  @override
  State<SalePage> createState() => _SalePageState();
}

class _SalePageState extends State<SalePage> with PosPageState {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _active = false;

  List<Category> _categories = [];
  List<Product> _products = [];
  Map<int, double> _stock = {};
  Map<int, double> _cartQuantities = {};
  bool _hasSale = false;
  double _cartTotal = 0;
  int _cartLines = 0;

  /// Desktop (Windows / Linux / macOS) keeps the search box focused so a USB
  /// barcode scanner can type straight into the Sale page.
  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ActivePageScope.of(context);
    if (active == _active) return;
    _active = active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_active) {
        if (_searchFocusNode.hasFocus) _searchFocusNode.unfocus();
      } else if (_isDesktop) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  /// F2: jump to the search box (selects any text so the next keystroke or
  /// scanner scan replaces it).
  void _focusSearch() {
    _searchFocusNode.requestFocus();
    final text = _searchController.text;
    if (text.isNotEmpty) {
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: text.length,
      );
    }
  }

  /// Enter from the search box: USB barcode scanners send the code followed
  /// by Enter, so an exact barcode match (or the only visible product) is
  /// added to the cart and the box is cleared for the next scan.
  Future<void> _submitSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    final lower = query.toLowerCase();
    Product? match;
    for (final p in _products) {
      if (p.barcode.trim().isNotEmpty &&
          p.barcode.trim().toLowerCase() == lower) {
        match = p;
        break;
      }
    }
    if (match == null) {
      final visible = _visibleProducts;
      if (visible.length == 1) match = visible.single;
    }
    if (match == null) {
      final visible = _visibleProducts.length;
      showToast(
        context,
        visible > 1
            ? 'No exact match for "$query" — pick a product from the list'
            : 'No product found for "$query"',
      );
      return;
    }
    final product = match;
    _searchController.clear();
    setState(() {});
    if (product.isPack) {
      await _showPackPieceDialog(product);
    } else {
      await _tryAddProduct(product);
    }
    if (mounted && _searchFocusNode.hasFocus == false) {
      // Keep the cursor in the search box for the next scan.
      _searchFocusNode.requestFocus();
    }
  }

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final catalog = Inventory.instance.productCatalog;
      final stockApi = Inventory.instance.stock;
      final categories = await catalog.getAllCategories();
      final products = await catalog.searchProduct('');
      final stockMap = <int, double>{};
      for (final p in products) {
        stockMap[p.id] = await stockApi.getStockSumDoubleById(p.id);
      }
      final cart = <int, double>{};
      final sale = Register.instance.currentSaleOrNull;
      if (sale != null) {
        for (final item in sale.allLineItem) {
          cart[item.product.id] = (cart[item.product.id] ?? 0) + item.quantity;
        }
      }
      if (!isCurrent(token)) return;
      setState(() {
        _categories = categories;
        _products = products;
        _stock = stockMap;
        _cartQuantities = cart;
        _hasSale = sale != null;
        _cartTotal = sale?.total ?? 0;
        _cartLines = sale?.allLineItem.length ?? 0;
      });
    } catch (e) {
      debugPrint('SalePage reload failed: $e');
    }
  }

  double _stockOf(int productId) => _stock[productId] ?? 0.0;
  double _inCartOf(int productId) => _cartQuantities[productId] ?? 0.0;

  List<Product> get _visibleProducts {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _products;
    return _products
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.barcode.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> _tryAddProduct(Product product) async {
    final currentStock = _stockOf(product.id);
    final inCart = _inCartOf(product.id);
    if (currentStock - inCart < 1.0) {
      showToast(context, 'Insufficient stock');
      return;
    }
    await Register.instance.addItem(product, 1.0, false);
    if (mounted) app.refreshAll();
  }

  Future<void> _tryAddProductPiece(Product product) async {
    final currentStock = _stockOf(product.id);
    final inCart = _inCartOf(product.id);
    final ppp = product.piecesPerPack > 0 ? product.piecesPerPack : 1;
    final pieceQuantity = 1.0 / ppp;
    if (currentStock - inCart < pieceQuantity) {
      showToast(context, 'Insufficient stock');
      return;
    }
    await Register.instance.addItem(product, pieceQuantity, true);
    if (mounted) app.refreshAll();
  }

  Future<void> _scan() async {
    final code = await ScanPage.scan(context);
    if (code == null || !mounted) return;
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    Product? match;
    for (final p in _products) {
      if (p.barcode.trim().isNotEmpty && p.barcode.trim() == trimmed) {
        match = p;
        break;
      }
    }
    if (match == null) {
      _searchController.text = trimmed;
      setState(() {});
      showToast(context, 'No product found for barcode $trimmed');
      return;
    }
    final product = match;
    if (product.isPack) {
      await _showPackPieceDialog(product);
    } else {
      await _tryAddProduct(product);
    }
  }

  Future<void> _clearCart() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Clear Cart?',
      message: 'Remove all items from the current sale?',
      positiveLabel: 'Clear Cart',
    );
    if (!confirmed || !mounted) return;
    await Register.instance.cancelSale();
    if (mounted) app.refreshAll();
  }

  String _packStockSummary(Product product, double remaining) {
    final ppp = product.piecesPerPack > 0 ? product.piecesPerPack : 1;
    final totalPieces = (remaining * ppp).round();
    final packs = totalPieces ~/ ppp;
    final pieces = totalPieces % ppp;
    if (packs > 0 && pieces > 0) return '$packs Pk, $pieces Pc';
    if (packs > 0) return '$packs Pk';
    return '$pieces Pc';
  }

  String _plainStockSummary(double remaining) =>
      remaining == remaining.truncateToDouble()
      ? remaining.toInt().toString()
      : remaining.toStringAsFixed(2);

  Future<void> _showPackPieceDialog(Product product) async {
    final remaining = _stockOf(product.id) - _inCartOf(product.id);
    final stockStr = product.isPack
        ? _packStockSummary(product, remaining)
        : _plainStockSummary(remaining);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final surface = AppSurface.of(dialogContext);
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconBadge(
                        icon: Icons.inventory_2_rounded,
                        color: AppColors.indigo,
                        size: 42,
                        radius: 13,
                        gradient: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Select Option',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: surface.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: surface.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _PackPieceOption(
                          icon: Icons.inventory_2_rounded,
                          color: AppColors.indigo,
                          label: 'Whole Pack',
                          caption:
                              '${product.piecesPerPack > 0 ? product.piecesPerPack : 1} pcs',
                          price: peso(product.unitPrice),
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            _tryAddProduct(product);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PackPieceOption(
                          icon: Icons.category_rounded,
                          color: AppColors.violet,
                          label: 'Piece',
                          caption: 'per piece',
                          price: peso(product.piecePrice),
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            _tryAddProductPiece(product);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: surface.tint(AppColors.amber, 0.13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.warehouse_rounded,
                          size: 15,
                          color: AppColors.amber,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Stock available: $stockStr',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: surface.isDark
                                  ? Colors.white
                                  : AppColors.slate700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  int _columnsFor(double width) {
    if (width >= 1000) return 7;
    if (width >= 820) return 6;
    if (width >= 640) return 5;
    if (width >= 460) return 4;
    return 3;
  }

  Future<void> _showEditPopup(LineItem item) async {
    final product = item.product;
    final isPackPiece = product.isPack && item.isPieceSale;
    final ppp = product.piecesPerPack > 0 ? product.piecesPerPack : 1;
    var displayQty = item.quantity;
    if (isPackPiece) displayQty = (item.quantity * ppp).roundToDouble();

    final result = await showDialog<_EditItemResult>(
      context: context,
      builder: (_) => _EditItemDialog(
        productName: product.name,
        initialQty: displayQty.truncate().toString(),
        initialPrice: item.priceAtSale.toString(),
      ),
    );
    if (result == null || !mounted) return;
    if (result.remove) {
      await Register.instance.removeItem(item);
    } else {
      final sale = Register.instance.currentSaleOrNull;
      if (sale == null) return;
      final actualQty = isPackPiece ? result.qty / ppp : result.qty;
      await Register.instance.updateItem(
        sale.id,
        item,
        actualQty,
        result.price,
      );
    }
    if (mounted) app.refreshAll();
  }

  void _handleLongPress(Product product) {
    final sale = Register.instance.currentSaleOrNull;
    if (sale != null) {
      for (final item in sale.allLineItem) {
        if (item.product.id == product.id) {
          _showEditPopup(item);
          return;
        }
      }
    }
    showToast(context, 'Item not in cart yet');
  }

  Future<void> _openCheckout() async {
    if (!Register.instance.hasSale) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const CheckoutPage()));
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final query = _searchController.text.trim();
    final products = _visibleProducts;

    final sections = <Widget>[];
    for (final category in _categories) {
      final catProducts = products
          .where((p) => p.categoryId == category.id)
          .toList();
      if (catProducts.isNotEmpty) {
        sections.add(_categoryHeader(category));
        sections.add(_productGrid(catProducts, category));
      }
    }
    final noCatProducts = products.where((p) => p.categoryId == -1).toList();
    if (noCatProducts.isNotEmpty) {
      sections.add(_categoryHeader(null));
      sections.add(_productGrid(noCatProducts, null));
    }
    if (query.isEmpty) sections.add(_addProductRow());

    // PC shortcuts: F2 focuses the search box, F4 goes to the counter.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f2): _focusSearch,
        const SingleActivator(LogicalKeyboardKey.f4): _openCheckout,
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        child: Material(
          color: surface.bg,
          child: Column(
            children: [
              _searchBar(surface),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 190),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (products.isEmpty && query.isNotEmpty)
                              _emptySearch(surface, query),
                            ...sections,
                          ],
                        ),
                      ),
                    ),
                    if (_hasSale)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _bottomBar(surface),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchBar(AppSurface surface) {
    final hasText = _searchController.text.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('sale-search-field'),
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitSearch(),
              // Keep the cursor in the box when clicking product cards, so a
              // USB barcode scanner and F2 / F4 keep working on a PC.
              onTapOutside: (_) {},
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 14, color: surface.text),
              decoration: surface
                  .inputDecoration(
                    hint: 'Search products...',
                    icon: Icons.search_rounded,
                    dense: true,
                  )
                  .copyWith(
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    suffixIcon: hasText
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: surface.muted,
                            ),
                            onPressed: () => setState(_searchController.clear),
                          )
                        : null,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Scan barcode',
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppGradients.brand,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.indigo.withValues(alpha: 0.32),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const Key('sale-scan'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _scan,
                  child: const Icon(
                    Icons.qr_code_scanner_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptySearch(AppSurface surface, String query) {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 56, color: surface.faint),
          const SizedBox(height: 10),
          Text(
            'No products found for "$query"',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: surface.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Try a different name or barcode.',
            textAlign: TextAlign.center,
            style: TextStyle(color: surface.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  /// Picks a legible tint of [color] for text on the current theme.
  Color _readable(Color color, bool isDark) {
    final hsl = HSLColor.fromColor(color);
    if (isDark) {
      return hsl
          .withLightness(math.max(0.62, math.min(0.78, hsl.lightness)))
          .toColor();
    }
    return hsl.withLightness(math.min(hsl.lightness, 0.42)).toColor();
  }

  Widget _categoryHeader(Category? category) {
    final surface = AppSurface.of(context);
    final color = category != null
        ? parseHexColor(category.color, fallback: AppColors.indigo)
        : AppColors.slate500;
    final label = category != null
        ? category.name.toUpperCase()
        : 'NO CATEGORY';
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8, left: 2, right: 2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: surface.tint(color, 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (category != null && category.icon.isNotEmpty) ...[
                  Text(category.icon, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: _readable(color, surface.isDark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 1, color: surface.border)),
        ],
      ),
    );
  }

  Widget _productGrid(List<Product> products, Category? category) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final columns = _columnsFor(constraints.maxWidth);
        final cellWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final product in products)
              SizedBox(
                width: cellWidth,
                child: _SaleProductCard(
                  product: product,
                  category: category,
                  cartQty: _cartQuantities[product.id],
                  stock: _stockOf(product.id),
                  onTap: () {
                    if (product.isPack) {
                      _showPackPieceDialog(product);
                    } else {
                      _tryAddProduct(product);
                    }
                  },
                  onLongPress: () => _handleLongPress(product),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _addProductRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final surface = AppSurface.of(context);
        const spacing = 8.0;
        final columns = _columnsFor(constraints.maxWidth);
        final cellWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        final accent = surface.isDark
            ? const Color(0xFFA5B4FC)
            : AppColors.indigo;
        return Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Wrap(
            spacing: spacing,
            children: [
              SizedBox(
                width: cellWidth,
                height: 132,
                child: CustomPaint(
                  painter: DashedRRectPainter(
                    color: accent.withValues(alpha: 0.55),
                    radius: 16,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => showAddProductDialog(context),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const IconBadge(
                            icon: Icons.add_rounded,
                            color: AppColors.indigo,
                            size: 40,
                            radius: 13,
                            gradient: true,
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'ADD PRODUCT',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _bottomBar(AppSurface surface) {
    final itemLabel = _cartLines == 1
        ? '1 item in cart'
        : '$_cartLines items in cart';
    return Container(
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: surface.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: surface.isDark ? 0.5 : 0.14),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const IconBadge(
                  icon: Icons.shopping_bag_rounded,
                  color: AppColors.success,
                  size: 40,
                  radius: 12,
                  gradient: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: surface.muted,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          peso(_cartTotal),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('sale-clear-cart'),
                  onPressed: _clearCart,
                  icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                  label: const Text('Clear'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    foregroundColor: AppColors.red,
                    side: BorderSide(
                      color: AppColors.red.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 13,
                  color: surface.faint,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'press and hold to edit quantity and price',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: surface.muted, fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PosButton(
              key: const Key('sale-go-to-counter'),
              label: 'Go To Counter',
              icon: Icons.arrow_forward_rounded,
              color: AppColors.green,
              height: 52,
              width: double.infinity,
              onPressed: _openCheckout,
              textStyle: const TextStyle(fontSize: 17),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackPieceOption extends StatelessWidget {
  const _PackPieceOption({
    required this.icon,
    required this.color,
    required this.label,
    required this.caption,
    required this.price,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String caption;
  final String price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final radius = BorderRadius.circular(16);
    return Material(
      color: surface.tint(color, 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: color.withValues(alpha: 0.42), width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconBadge(
                icon: icon,
                color: color,
                size: 46,
                radius: 14,
                gradient: true,
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(
                  color: surface.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                style: TextStyle(color: surface.muted, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Text(
                price,
                style: TextStyle(
                  color: surface.isDark ? const Color(0xFFA5B4FC) : color,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaleProductCard extends StatelessWidget {
  const _SaleProductCard({
    required this.product,
    required this.category,
    required this.cartQty,
    required this.stock,
    required this.onTap,
    required this.onLongPress,
  });

  final Product product;
  final Category? category;
  final double? cartQty;
  final double stock;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  String? get _badgeText {
    final qty = cartQty;
    if (qty == null || qty <= 0) return null;
    if (product.isPack) {
      final ppp = product.piecesPerPack > 0 ? product.piecesPerPack : 1;
      final totalPieces = (qty * ppp).round();
      final packs = totalPieces ~/ ppp;
      final pieces = totalPieces % ppp;
      if (packs > 0 && pieces > 0) return '${packs}Pk,${pieces}Pc';
      if (packs > 0) return '${packs}Pk';
      return '${pieces}Pc';
    }
    if (qty == qty.truncateToDouble()) return qty.truncate().toString();
    return qty.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final inCart = cartQty ?? 0.0;
    final outOfStock = stock - inCart <= 0;
    final badge = _badgeText;
    final accent = category != null
        ? parseHexColor(category!.color, fallback: AppColors.indigo)
        : AppColors.indigo;

    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: badge != null
              ? AppColors.indigo.withValues(alpha: surface.isDark ? 0.75 : 0.55)
              : surface.border,
          width: badge != null ? 1.4 : 1,
        ),
        boxShadow: surface.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 78,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ProductImage(imagePath: product.imagePath),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: 3,
                    color: accent.withValues(alpha: 0.85),
                  ),
                ),
                if (category != null && category!.icon.isNotEmpty)
                  Positioned(
                    top: 5,
                    left: 5,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.38),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        category!.icon,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                if (badge != null)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 22,
                        minHeight: 22,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppGradients.red,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: surface.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  outOfStock ? 'OUT OF STOCK' : peso(product.unitPrice),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: outOfStock
                        ? AppColors.red
                        : (surface.isDark
                              ? const Color(0xFFA5B4FC)
                              : AppColors.indigo),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (product.isPack)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${product.piecesPerPack > 0 ? product.piecesPerPack : 1} pcs/pack',
                      style: TextStyle(fontSize: 9.5, color: surface.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Opacity(opacity: outOfStock ? 0.45 : 1.0, child: card),
    );
  }
}

class _EditItemResult {
  const _EditItemResult.remove() : remove = true, qty = 0, price = 0;
  const _EditItemResult.update(this.qty, this.price) : remove = false;

  final bool remove;
  final double qty;
  final double price;
}

/// Cart-line editor that owns its text controllers for the whole lifetime of
/// the dialog route (disposing them only in [dispose], after the exit
/// animation completes).
class _EditItemDialog extends StatefulWidget {
  const _EditItemDialog({
    required this.productName,
    required this.initialQty,
    required this.initialPrice,
  });

  final String productName;
  final String initialQty;
  final String initialPrice;

  @override
  State<_EditItemDialog> createState() => _EditItemDialogState();
}

class _EditItemDialogState extends State<_EditItemDialog> {
  late final TextEditingController _qtyController;
  late final TextEditingController _priceController;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(text: widget.initialQty);
    _priceController = TextEditingController(text: widget.initialPrice);
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  void _submit() {
    final newQty = int.tryParse(_qtyController.text.trim());
    final newPrice = double.tryParse(_priceController.text.trim());
    if (newQty == null || newQty <= 0 || newPrice == null || newPrice < 0) {
      showToast(context, 'Invalid input');
      return;
    }
    Navigator.of(context)
        .pop(_EditItemResult.update(newQty.toDouble(), newPrice));
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.edit_rounded,
                    color: AppColors.indigo,
                    size: 44,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit Item',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.productName,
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
              Text(
                'Quantity',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: surface.muted,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: surface.text,
                ),
                decoration: surface.inputDecoration(
                  hint: 'Quantity',
                  icon: Icons.numbers_rounded,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Unit Price',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: surface.muted,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: surface.text,
                ),
                decoration: surface.inputDecoration(
                  hint: 'Unit Price',
                  icon: Icons.sell_rounded,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.of(context)
                              .pop(const _EditItemResult.remove()),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Remove'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: AppColors.red,
                        side: BorderSide(
                          color: AppColors.red.withValues(alpha: 0.4),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      label: 'Done',
                      color: AppColors.green,
                      height: 48,
                      icon: Icons.check_rounded,
                      onPressed: _submit,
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
