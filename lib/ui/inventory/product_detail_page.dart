import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/inventory/category.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../domain/inventory/product_lot.dart';
import '../../domain/security/pin_controller.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';
import 'restock_dialog.dart';
import 'stock_adjustment_dialog.dart';

/// Port of `ProductDetailActivity`: "Product Detail" tab (view / edit fields
/// and purchase history) and "Stock" tab (lot list), plus Restock action.
class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({super.key, required this.productId});

  final int productId;

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _PriceSnapshot {
  _PriceSnapshot(
    this.name,
    this.price,
    this.barcode,
    this.threshold,
    this.categoryId,
    this.isPack,
    this.piecesPerPack,
    this.piecePrice,
  );

  final String name;
  final String price;
  final String barcode;
  final String threshold;
  final int categoryId;
  final bool isPack;
  final String piecesPerPack;
  final String piecePrice;
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _thresholdController = TextEditingController();
  final TextEditingController _piecesPerPackController =
      TextEditingController();
  final TextEditingController _piecePriceController = TextEditingController();

  Product? _product;
  List<Category> _categories = [];
  List<ProductLot> _lots = [];
  int _stockSum = 0;
  int _selectedCategoryId = -1;
  bool _isPack = false;
  bool _editing = false;
  int _tab = 0;
  bool _loaded = false;
  _PriceSnapshot? _remember;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _barcodeController.dispose();
    _priceController.dispose();
    _thresholdController.dispose();
    _piecesPerPackController.dispose();
    _piecePriceController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final catalog = Inventory.instance.productCatalog;
    final stock = Inventory.instance.stock;
    final product = await catalog.getProductById(widget.productId);
    if (!mounted) return;
    if (product == null) {
      showToast(context, 'Error: Product not found');
      Navigator.of(context).pop();
      return;
    }
    final categories = await catalog.getAllCategories();
    final lots = await stock.getProductLotByProductId(widget.productId);
    final stockSum = await stock.getStockSumById(widget.productId);
    if (!mounted) return;
    setState(() {
      _product = product;
      _categories = categories;
      _lots = lots;
      _stockSum = stockSum;
      _isPack = product.isPack;
      _selectedCategoryId = product.categoryId;
      _loaded = true;
      if (!_editing) {
        _nameController.text = product.name;
        _priceController.text = product.unitPrice.toString();
        _barcodeController.text = product.barcode;
        _thresholdController.text = product.lowStockThreshold.toString();
        _piecesPerPackController.text = product.piecesPerPack.toString();
        _piecePriceController.text = peso(product.piecePrice);
      }
    });
  }

  void _startEdit() {
    final product = _product;
    if (product == null || _editing) return;
    setState(() {
      _remember = _PriceSnapshot(
        _nameController.text,
        product.unitPrice.toString(),
        _barcodeController.text,
        product.lowStockThreshold.toString(),
        _selectedCategoryId,
        _isPack,
        _piecesPerPackController.text,
        _piecePriceController.text,
      );
      _priceController.text = product.unitPrice.toString();
      _thresholdController.text = product.lowStockThreshold.toString();
      _editing = true;
    });
  }

  void _cancelEdit() {
    final snap = _remember;
    if (snap == null) return;
    setState(() {
      _editing = false;
      _nameController.text = snap.name;
      _priceController.text = snap.price;
      _barcodeController.text = snap.barcode;
      _thresholdController.text = snap.threshold;
      _selectedCategoryId = snap.categoryId;
      _isPack = snap.isPack;
      _piecesPerPackController.text = snap.piecesPerPack;
      _piecePriceController.text = snap.piecePrice;
    });
  }

  Future<void> _submitEdit() async {
    final product = _product;
    if (product == null) return;

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showToast(context, 'Please enter a product name.');
      return;
    }
    final priceStr = _priceController.text.replaceAll('₱', '').trim();
    final price = priceStr.isEmpty ? 0.0 : double.tryParse(priceStr);
    if (price == null || price < 0) {
      showToast(context, 'Invalid price.');
      return;
    }

    var piecesPerPack = 1;
    var piecePrice = 0.0;
    if (_isPack) {
      piecesPerPack = int.tryParse(_piecesPerPackController.text.trim()) ?? 1;
      if (piecesPerPack < 1) {
        showToast(context, 'Pieces per pack must be at least 1.');
        return;
      }
      final piecePriceStr = _piecePriceController.text
          .replaceAll('₱', '')
          .trim();
      final parsedPiecePrice = piecePriceStr.isEmpty
          ? 0.0
          : double.tryParse(piecePriceStr);
      if (parsedPiecePrice == null || parsedPiecePrice < 0) {
        showToast(context, 'Invalid price.');
        return;
      }
      piecePrice = parsedPiecePrice;
    }

    var threshold = int.tryParse(_thresholdController.text.trim()) ?? 0;
    if (threshold < 0) threshold = 0;

    product.name = name;
    product.unitPrice = price;
    product.barcode = _barcodeController.text.trim();
    product.lowStockThreshold = threshold;
    product.categoryId = _selectedCategoryId;
    product.isPack = _isPack;
    if (_isPack) {
      product.piecesPerPack = piecesPerPack;
      product.piecePrice = piecePrice;
    }

    await Inventory.instance.productCatalog.editProduct(product);
    if (!mounted) return;
    showToast(context, 'Changes saved successfully');
    setState(() => _editing = false);
    await _load();
    if (mounted) context.read<AppState>().refreshAll();
  }

  Future<void> _openRestock() async {
    final product = _product;
    if (product == null) return;
    await showRestockDialog(context, product);
    if (mounted) _load();
  }

  Future<void> _openAdjust() async {
    final product = _product;
    if (product == null) return;
    if (!await requirePin(context, PinAction.stockAdjust)) return;
    if (!mounted) return;
    await showStockAdjustmentDialog(context, product);
    if (mounted) _load();
  }

  void _handleBack() {
    if (_editing) {
      _cancelEdit();
    } else {
      Navigator.of(context).pop();
    }
  }

  String _formatLotDate(String raw) {
    try {
      final dt = DateFormat(
        DateTimeStrategy.sqlDateTimePattern,
        'en_US',
      ).parseStrict(raw);
      return DateTimeStrategy.formatDate(dt, DateTimeStrategy.customFormat);
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final product = _product;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: surface.bg,
        appBar: PosBackBar(
          title: _editing
              ? 'Editing: ${product?.name ?? 'Product'}'
              : 'Product Detail',
          onBack: _handleBack,
          actions: [
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Colors.white),
              tooltip: 'Edit',
              onPressed: product == null || _editing ? null : _startEdit,
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
              color: surface.card,
              onSelected: (value) {
                if (value == 'restock') {
                  _openRestock();
                } else if (value == 'adjust') {
                  _openAdjust();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem<String>(value: 'restock', child: Text('Restock')),
                PopupMenuItem<String>(
                  value: 'adjust',
                  child: Text('Adjust Stock'),
                ),
              ],
            ),
          ],
        ),
        body: !_loaded || product == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: PosSegmented<int>(
                      height: 42,
                      fontSize: 12.5,
                      gradient: AppGradients.brandSoft,
                      items: const [
                        PosSegment<int>(
                          0,
                          'Product Detail',
                          icon: Icons.info_rounded,
                        ),
                        PosSegment<int>(
                          1,
                          'Stock',
                          icon: Icons.warehouse_rounded,
                        ),
                      ],
                      value: _tab,
                      onChanged: (value) => setState(() => _tab = value),
                    ),
                  ),
                  Expanded(
                    child: _tab == 0
                        ? _buildDetailTab(surface, product)
                        : _buildStockTab(surface),
                  ),
                  if (_editing)
                    Container(
                      decoration: BoxDecoration(
                        color: surface.card,
                        border: Border(top: BorderSide(color: surface.border)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: surface.isDark ? 0.4 : 0.08,
                            ),
                            blurRadius: 18,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          child: PosButton(
                            label: 'SAVE',
                            icon: Icons.save_rounded,
                            color: AppColors.success,
                            height: 52,
                            width: double.infinity,
                            onPressed: _submitEdit,
                            textStyle: const TextStyle(
                              fontSize: 16,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  InputDecoration _valueDecoration(
    AppSurface surface, {
    String? hint,
    double hintSize = 14,
  }) {
    final hintStyle = TextStyle(
      color: surface.faint,
      fontSize: hintSize,
      fontWeight: FontWeight.w700,
    );
    if (!_editing) {
      return InputDecoration(
        hintText: hint,
        hintStyle: hintStyle,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      );
    }
    final radius = BorderRadius.circular(10);
    return InputDecoration(
      hintText: hint,
      hintStyle: hintStyle,
      isDense: true,
      filled: true,
      fillColor: surface.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: surface.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: surface.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: surface.primary, width: 1.6),
      ),
    );
  }

  Widget _detailRow(AppSurface surface, String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: Text(
              label,
              style: TextStyle(
                color: surface.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailTab(AppSurface surface, Product product) {
    final categoryIndex =
        _categories.indexWhere((c) => c.id == _selectedCategoryId) + 1;
    final successColor = surface.isDark
        ? const Color(0xFF4ADE80)
        : AppColors.success;
    final dangerColor = surface.isDark
        ? const Color(0xFFFCA5A5)
        : AppColors.danger;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      color: surface.field,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: surface.border),
                      boxShadow: surface.shadow,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ProductImage(imagePath: product.imagePath),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameController,
                  readOnly: !_editing,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: surface.text,
                  ),
                  decoration: _valueDecoration(
                    surface,
                    hint: 'Product Name',
                    hintSize: 20,
                  ),
                  onSubmitted: _editing ? (_) => _submitEdit() : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: surface.border),
                ),
                _detailRow(
                  surface,
                  'Category',
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      isDense: true,
                      alignment: Alignment.centerRight,
                      value: categoryIndex < 0 ? 0 : categoryIndex,
                      dropdownColor: surface.card,
                      style: TextStyle(
                        color: surface.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      iconEnabledColor: surface.muted,
                      items: [
                        const DropdownMenuItem<int>(
                          value: 0,
                          child: Text('No Category'),
                        ),
                        for (var i = 0; i < _categories.length; i++)
                          DropdownMenuItem<int>(
                            value: i + 1,
                            child: Text(_categories[i].name),
                          ),
                      ],
                      onChanged: _editing
                          ? (value) {
                              if (value == null) return;
                              setState(() {
                                _selectedCategoryId = value == 0
                                    ? -1
                                    : _categories[value - 1].id;
                              });
                            }
                          : null,
                    ),
                  ),
                ),
                _detailRow(
                  surface,
                  'Barcode',
                  TextField(
                    controller: _barcodeController,
                    readOnly: !_editing,
                    textAlign: TextAlign.right,
                    style: TextStyle(color: surface.text, fontSize: 14),
                    decoration: _valueDecoration(surface),
                  ),
                ),
                _detailRow(
                  surface,
                  'Sale Price',
                  TextField(
                    controller: _priceController,
                    readOnly: !_editing,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(
                      color: successColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: _valueDecoration(surface),
                  ),
                ),
                _detailRow(
                  surface,
                  'Stock Alert',
                  TextField(
                    controller: _thresholdController,
                    readOnly: !_editing,
                    textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    style: TextStyle(
                      color: dangerColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: _valueDecoration(surface),
                  ),
                ),
                _detailRow(
                  surface,
                  'Total Stock',
                  Text(
                    '$_stockSum',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: surface.text,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: surface.border),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: surface.tint(AppColors.violet, 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.violet.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        height: 40,
                        child: Checkbox(
                          value: _isPack,
                          onChanged: _editing
                              ? (value) =>
                                    setState(() => _isPack = value ?? false)
                              : null,
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _editing
                              ? () => setState(() => _isPack = !_isPack)
                              : null,
                          child: Text(
                            'Sell by Pieces? (Break Pack)',
                            style: TextStyle(
                              color: surface.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isPack) ...[
                  const SizedBox(height: 6),
                  _detailRow(
                    surface,
                    'Pieces per Pack',
                    TextField(
                      controller: _piecesPerPackController,
                      readOnly: !_editing,
                      textAlign: TextAlign.right,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: surface.text, fontSize: 14),
                      decoration: _valueDecoration(surface),
                    ),
                  ),
                  _detailRow(
                    surface,
                    'Price per Piece',
                    TextField(
                      controller: _piecePriceController,
                      readOnly: !_editing,
                      textAlign: TextAlign.right,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(
                        color: successColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: _valueDecoration(surface),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (!_editing)
                  PosButton(
                    label: 'EDIT',
                    icon: Icons.edit_rounded,
                    color: AppColors.indigo,
                    height: 48,
                    onPressed: _startEdit,
                  )
                else
                  PosButton(
                    label: 'CANCEL',
                    icon: Icons.close_rounded,
                    color: AppColors.red,
                    height: 48,
                    onPressed: _cancelEdit,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const IconBadge(
                icon: Icons.history_rounded,
                color: AppColors.pink,
                size: 32,
                radius: 10,
              ),
              const SizedBox(width: 8),
              Text(
                'PURCHASE DETAILS (EXPENSE)',
                style: TextStyle(
                  color: surface.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: surface.cardDecoration(radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: surface.field,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 12,
                        child: Text(
                          'Date',
                          style: TextStyle(
                            color: surface.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 10,
                        child: Text(
                          'Unit Cost',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: surface.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 8,
                        child: Text(
                          'Qty',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: surface.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_lots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No purchase history found.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: surface.muted),
                    ),
                  )
                else
                  for (var i = 0; i < _lots.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: surface.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 12,
                            child: Text(
                              _formatLotDate(_lots[i].dateAdded),
                              style: TextStyle(
                                color: surface.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Text(
                              peso(_lots[i].unitCost),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: AppColors.cyan,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 8,
                            child: Text(
                              _lots[i].quantity.toString(),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: surface.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockTab(AppSurface surface) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: surface.cardDecoration(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 40,
              decoration: const BoxDecoration(gradient: AppGradients.brand),
              child: const Row(
                children: [
                  Expanded(
                    flex: 50,
                    child: Center(
                      child: Text(
                        'Date Added',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 25,
                    child: Center(
                      child: Text(
                        'Unit Price',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 25,
                    child: Center(
                      child: Text(
                        'Quantity',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _lots.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.warehouse_rounded,
                              size: 44,
                              color: surface.faint,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No stock lots yet.',
                              style: TextStyle(
                                color: surface.muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _lots.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: surface.border),
                      itemBuilder: (context, index) {
                        final lot = _lots[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 50,
                                child: Text(
                                  _formatLotDate(lot.dateAdded),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: surface.text,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 25,
                                child: Text(
                                  peso(lot.unitCost),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.cyan,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 25,
                                child: Text(
                                  lot.quantity.toString(),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: surface.text,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
