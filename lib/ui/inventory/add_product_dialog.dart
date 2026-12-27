import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../domain/finance/finance_controller.dart';
import '../../domain/inventory/category.dart';
import '../../domain/inventory/inventory.dart';
import '../../domain/inventory/product.dart';
import '../../services/product_image_storage.dart';
import '../scan_page.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';
import 'add_category_dialog.dart';

Future<void> showAddProductDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const AddProductDialog(),
  );
}

/// Port of `AddProductDialogFragment`: image, category, barcode (scan or
/// type), name, sale price, low stock threshold, break-pack options and
/// optional initial purchase (lot + "Inventory" expense).
class AddProductDialog extends StatefulWidget {
  const AddProductDialog({super.key});

  @override
  State<AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<AddProductDialog> {
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _thresholdController = TextEditingController();
  final TextEditingController _piecesPerPackController =
      TextEditingController();
  final TextEditingController _piecePriceController = TextEditingController();
  final TextEditingController _initialQuantityController =
      TextEditingController();
  final TextEditingController _costPriceController = TextEditingController();

  List<Category> _categories = [];
  int _selectedCategoryId = -1;
  bool _isPack = false;
  String _imagePath = '';
  Uint8List? _previewBytes;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _nameController.dispose();
    _priceController.dispose();
    _thresholdController.dispose();
    _piecesPerPackController.dispose();
    _piecePriceController.dispose();
    _initialQuantityController.dispose();
    _costPriceController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await Inventory.instance.productCatalog
          .getAllCategories();
      if (!mounted) return;
      setState(() => _categories = categories);
    } catch (_) {}
  }

  Future<void> _addCategory() async {
    final added = await showAddCategoryDialog(context);
    if (added == true) await _loadCategories();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final savedPath = await saveProductImage(file);
      if (!mounted) return;
      if (savedPath == null) {
        showToast(context, 'Failed to save image');
        return;
      }
      setState(() {
        _imagePath = savedPath;
        _previewBytes = bytes;
      });
    } catch (_) {
      if (mounted) showToast(context, 'Failed to save image');
    }
  }

  Future<void> _scanBarcode() async {
    final result = await ScanPage.scan(context);
    if (result != null && result.isNotEmpty && mounted) {
      setState(() => _barcodeController.text = result);
    }
  }

  Future<void> _logInventoryExpense(
    String productName,
    int qty,
    double cost,
  ) async {
    final finance = FinanceController.instance;
    final catId = await finance.findOrCreateCategory('Inventory', 'EXPENSE');
    if (catId != -1) {
      await finance.addTransaction(
        catId,
        qty * cost,
        DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now()),
        'CASH',
        'Initial stock for $productName ($qty x $cost)',
        'EXPENSE',
      );
    }
  }

  void _clearAll() {
    _barcodeController.clear();
    _priceController.clear();
    _nameController.clear();
    _initialQuantityController.clear();
    _thresholdController.clear();
    _costPriceController.clear();
    _piecesPerPackController.clear();
    _piecePriceController.clear();
    _imagePath = '';
    _previewBytes = null;
    _isPack = false;
    _selectedCategoryId = -1;
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showToast(context, 'Please enter a product name.');
      return;
    }

    final barcode = _barcodeController.text.trim();
    final priceStr = _priceController.text.trim();
    final qtyStr = _initialQuantityController.text.trim();
    final thresholdStr = _thresholdController.text.trim();
    final costStr = _costPriceController.text.trim();

    final price = priceStr.isEmpty ? 0.0 : double.tryParse(priceStr);
    if (price == null || price < 0) {
      showToast(context, 'Invalid price.');
      return;
    }
    var threshold = int.tryParse(thresholdStr) ?? 10;
    if (threshold < 0) threshold = 0;
    final categoryId = _selectedCategoryId;

    final isPack = _isPack;
    var pieces = 1;
    var piecePrice = 0.0;
    if (isPack) {
      pieces = int.tryParse(_piecesPerPackController.text.trim()) ?? 1;
      if (pieces < 1) {
        showToast(context, 'Pieces per pack must be at least 1.');
        return;
      }
      final piecePriceStr = _piecePriceController.text.trim();
      final parsedPiecePrice = piecePriceStr.isEmpty
          ? 0.0
          : double.tryParse(piecePriceStr);
      if (parsedPiecePrice == null || parsedPiecePrice < 0) {
        showToast(context, 'Invalid price.');
        return;
      }
      piecePrice = parsedPiecePrice;
    }

    // Optional initial purchase: either both fields are filled or neither.
    int? initialQty;
    double? initialCost;
    if (qtyStr.isNotEmpty || costStr.isNotEmpty) {
      initialQty = int.tryParse(qtyStr);
      initialCost = double.tryParse(costStr);
      if (initialQty == null ||
          initialCost == null ||
          initialQty <= 0 ||
          initialCost < 0) {
        showToast(context, 'Invalid purchase details.');
        return;
      }
    }

    setState(() => _busy = true);
    try {
      final catalog = Inventory.instance.productCatalog;
      final productId = await catalog.addProduct(
        Product(
          Product.undefinedId,
          name,
          barcode,
          price,
          imagePath: _imagePath,
          lowStockThreshold: threshold,
          categoryId: categoryId,
          isPack: isPack,
          piecesPerPack: pieces,
          piecePrice: piecePrice,
        ),
      );

      if (productId != -1) {
        if (initialQty != null && initialCost != null) {
          try {
            final newProduct = await catalog.getProductById(productId);
            if (newProduct != null) {
              await Inventory.instance.stock.addProductLot(
                DateTimeStrategy.getCurrentTime(),
                initialQty.toDouble(),
                newProduct,
                initialCost,
              );
              await _logInventoryExpense(name, initialQty, initialCost);
            }
          } catch (_) {}
        }
        if (!mounted) return;
        showToast(context, 'Success, $name');
        context.read<AppState>().refreshAll();
        _clearAll();
        Navigator.of(context).pop();
      } else {
        if (mounted) {
          showToast(context, 'Fail');
          setState(() => _busy = false);
        }
      }
    } catch (_) {
      if (mounted) {
        showToast(context, 'Fail');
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
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: surface.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final categoryIndex =
        _categories.indexWhere((c) => c.id == _selectedCategoryId) +
        1; // 0 = No Category

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.add_box_rounded,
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
                          'Add New Product',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Fill in the product details below',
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
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: surface.muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _label(surface, 'Product Image'),
              SizedBox(
                height: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: surface.field,
                        child: _previewBytes != null
                            ? Image.memory(_previewBytes!, fit: BoxFit.cover)
                            : ProductImage(imagePath: _imagePath),
                      ),
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: Row(
                          children: [
                            _ImagePickButton(
                              icon: Icons.photo_camera_rounded,
                              label: 'Camera',
                              onTap: () => _pickImage(ImageSource.camera),
                            ),
                            const SizedBox(width: 8),
                            _ImagePickButton(
                              icon: Icons.photo_library_rounded,
                              label: 'Gallery',
                              onTap: () => _pickImage(ImageSource.gallery),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _label(surface, 'Category'),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: surface.field,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: surface.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: categoryIndex < 0 ? 0 : categoryIndex,
                          dropdownColor: surface.card,
                          style: TextStyle(
                            color: surface.text,
                            fontSize: 15,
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
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() {
                              _selectedCategoryId = value == 0
                                  ? -1
                                  : _categories[value - 1].id;
                            });
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: _addCategory,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: AppColors.indigo,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Icon(Icons.add_rounded, size: 22),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _label(surface, 'Barcode'),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _barcodeController,
                      style: TextStyle(color: surface.text, fontSize: 15),
                      decoration: surface.inputDecoration(
                        hint: 'Scan or type',
                        icon: Icons.qr_code_rounded,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PosButton(
                    label: 'SCAN',
                    icon: Icons.qr_code_scanner_rounded,
                    color: AppColors.cyan,
                    height: 50,
                    onPressed: _scanBarcode,
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _label(surface, 'Name'),
              TextField(
                controller: _nameController,
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'Product Name',
                  icon: Icons.inventory_2_rounded,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label(surface, 'Sale Price'),
                        TextField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(color: surface.text, fontSize: 15),
                          decoration: surface.inputDecoration(
                            hint: '0.00',
                            icon: Icons.payments_rounded,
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
                        _label(surface, 'Low Stock Threshold'),
                        TextField(
                          controller: _thresholdController,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: surface.text, fontSize: 15),
                          decoration: surface.inputDecoration(
                            hint: '10',
                            icon: Icons.notifications_active_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: surface.tint(AppColors.violet, 0.07),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.violet.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 32,
                          height: 36,
                          child: Checkbox(
                            value: _isPack,
                            onChanged: (value) =>
                                setState(() => _isPack = value ?? false),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _isPack = !_isPack),
                            child: Text(
                              'Sell by Pieces? (Break Pack)',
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
                    if (_isPack) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _label(surface, 'Pieces per Pack'),
                                TextField(
                                  controller: _piecesPerPackController,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(
                                    color: surface.text,
                                    fontSize: 15,
                                  ),
                                  decoration: surface.inputDecoration(
                                    hint: '1',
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
                                _label(surface, 'Price per Piece'),
                                TextField(
                                  controller: _piecePriceController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  style: TextStyle(
                                    color: surface.text,
                                    fontSize: 15,
                                  ),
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
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 1, color: surface.border),
              ),
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.shopping_cart_checkout_rounded,
                    color: AppColors.pink,
                    size: 34,
                    radius: 10,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Purchase Details (Expense)',
                          style: TextStyle(
                            color: AppColors.pink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Optional: adds initial stock and logs the expense',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label(surface, 'Quantity'),
                        TextField(
                          controller: _initialQuantityController,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: surface.text, fontSize: 15),
                          decoration: surface.inputDecoration(hint: '0'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label(surface, 'Cost Price (Unit)'),
                        TextField(
                          controller: _costPriceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(color: surface.text, fontSize: 15),
                          decoration: surface.inputDecoration(hint: '0.00'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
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
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      label: 'Done',
                      icon: Icons.check_rounded,
                      color: AppColors.green,
                      height: 50,
                      onPressed: _busy ? null : _confirm,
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

class _ImagePickButton extends StatelessWidget {
  const _ImagePickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
