import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../core/prefs.dart';
import '../../domain/sale/sale.dart';
import '../../domain/sale/sale_ledger.dart';
import '../../domain/sale/sale_return.dart';
import '../../domain/sale/sale_return_controller.dart';
import '../../domain/security/pin_controller.dart';
import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../../services/printer_service.dart';
import '../../services/receipt_pdf.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sale_return_page.dart';

/// On-screen receipt with DONE / PRINT RECEIPT actions
/// (port of `ReceiptPreviewActivity`).
class ReceiptPreviewPage extends StatefulWidget {
  const ReceiptPreviewPage({
    super.key,
    required this.saleId,
    required this.amountPaid,
  });

  final int saleId;
  final double amountPaid;

  @override
  State<ReceiptPreviewPage> createState() => _ReceiptPreviewPageState();
}

class _ReceiptPreviewPageState extends State<ReceiptPreviewPage> {
  Sale? _sale;
  bool _loaded = false;
  CustomerLedgerEntry? _chargeEntry;
  String? _utangCustomerName;
  double? _utangBalanceAfter;
  List<SaleReturn> _returns = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Sale? sale;
    try {
      sale = await SaleLedger.instance.getSaleById(widget.saleId);
    } catch (_) {}
    if (!mounted) return;
    if (sale == null) {
      showToast(context, 'Error loading sale data');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _returnToSale();
      });
      return;
    }
    CustomerLedgerEntry? chargeEntry;
    String? customerName;
    double? balanceAfter;
    try {
      final customers = CustomerController.instance;
      final entry = await customers.getChargeForSale(widget.saleId);
      if (entry != null) {
        chargeEntry = entry;
        final customer = await customers.getCustomerById(entry.customerId);
        customerName = customer?.name;
        balanceAfter = await customers.getBalanceAsOfEntry(
          entry.customerId,
          entry.id,
        );
      }
    } catch (_) {}
    var returns = <SaleReturn>[];
    try {
      returns = await SaleReturnController.instance.getReturnsForSale(
        widget.saleId,
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _sale = sale;
      _chargeEntry = chargeEntry;
      _utangCustomerName = customerName;
      _utangBalanceAfter = balanceAfter;
      _returns = returns;
      _loaded = true;
    });
  }

  void _returnToSale() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  double _changeFor(Sale sale) =>
      math.max(0, widget.amountPaid - sale.paidTotal);

  double get _refundedTotal {
    var sum = 0.0;
    for (final entry in _returns) {
      sum += entry.amount;
    }
    return roundMoney(sum);
  }

  bool _isUtang(Sale sale) =>
      sale.paymentMethod == 'UTANG' || _chargeEntry != null;

  Future<void> _openAdjustments() async {
    final sale = _sale;
    if (sale == null) return;
    if (!await requirePin(context, PinAction.voidRefund)) return;
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => SaleReturnPage(saleId: sale.id)),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _printReceipt() async {
    if (BluetoothPrinterService.instance.isSupported) {
      await _printToBluetooth();
    } else {
      await _printToSystem();
    }
  }

  /// PC / web: opens the system print dialog with a PDF sized to the receipt
  /// paper (58mm or 80mm), so any installed printer can print it.
  Future<void> _printToSystem() async {
    final sale = _sale;
    if (sale == null) return;
    try {
      final prefs = AppPrefs.instance;
      final bytes = await buildReceiptPdf(
        ReceiptPdfData(
          sale: sale,
          amountPaid: widget.amountPaid,
          isUtang: _isUtang(sale),
          customerName: _utangCustomerName,
          balanceAfter: _utangBalanceAfter,
          refundedTotal: _refundedTotal,
          address: prefs.receiptAddress,
          phone: prefs.receiptPhone,
          hidePhone: prefs.receiptHidePhone,
        ),
        format: receiptPaperFormat(prefs.printerPaperSize),
      );
      if (!mounted) return;
      final printed = await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Receipt_${sale.id}',
      );
      if (!mounted) return;
      if (!printed) showToast(context, 'Printing cancelled');
    } catch (_) {
      if (mounted) showToast(context, 'Printing failed');
    }
  }

  Future<void> _printToBluetooth() async {
    final address = AppPrefs.instance.printerAddress;
    if (address == null) {
      showToast(
        context,
        'No printer saved. Go to Settings -> Printers.',
        long: true,
      );
      return;
    }
    showToast(context, 'Connecting to printer...');
    final service = BluetoothPrinterService.instance;
    final success = await service.connect(address);
    if (!mounted) return;
    if (success) {
      _performActualPrint(service);
    } else {
      showToast(context, 'Printing failed: could not connect');
    }
  }

  void _performActualPrint(BluetoothPrinterService service) {
    final sale = _sale;
    if (sale == null) return;
    final prefs = AppPrefs.instance;
    final address = prefs.receiptAddress;
    final phone = prefs.receiptPhone;
    final hidePhone = prefs.receiptHidePhone;

    service.print(BluetoothPrinterService.reset);
    service.print(BluetoothPrinterService.alignCenter);
    service.print(BluetoothPrinterService.boldOn);
    service.print(BluetoothPrinterService.sizeLarge);
    service.printText('ROUZSEAN\n');
    service.printText('VARIETY STORE\n');
    service.print(BluetoothPrinterService.sizeNormal);
    service.print(BluetoothPrinterService.boldOff);
    service.printText('$address\n');
    if (!hidePhone) service.printText('Tel: $phone\n');

    service.print(BluetoothPrinterService.alignLeft);
    service.printText('--------------------------------\n');
    service.printText('TRX: #${sale.id}\n');
    service.printText('Date: ${sale.endTime}\n');
    service.printText('--------------------------------\n');

    for (final item in sale.allLineItem) {
      final p = item.product;
      var name = p.name;
      if (name.length > 20) name = '${name.substring(0, 17)}...';

      var qty = item.quantity;
      String unit;
      var pricePerUnit = item.priceAtSale;
      if (p.isPack) {
        if (item.isPieceSale) {
          unit = ' Pc';
          pricePerUnit = p.piecePrice;
          qty = (qty * p.piecesPerPack).roundToDouble();
        } else {
          unit = ' Pk';
        }
      } else {
        unit = 'x';
      }

      final qtyStr = qty == qty.truncateToDouble()
          ? qty.toInt().toString()
          : qty.toStringAsFixed(2);
      final totalPrice = item.totalPriceAtSale.toStringAsFixed(2);

      // 32-char thermal paper alignment (mirrors "%-22s %8s").
      service.printText('${name.padRight(22)} ${totalPrice.padLeft(8)}\n');
      if (p.isPack) {
        service.printText(
          '  $qtyStr$unit @ ${pricePerUnit.toStringAsFixed(2)}\n',
        );
      } else {
        service.printText(
          '  $qtyStr $unit @ ${pricePerUnit.toStringAsFixed(2)}\n',
        );
      }
    }

    service.printText('--------------------------------\n');
    service.print(BluetoothPrinterService.alignRight);
    if (sale.voided) {
      service.print(BluetoothPrinterService.boldOn);
      service.printText('*** VOIDED ***\n');
      service.print(BluetoothPrinterService.boldOff);
    }
    service.print(BluetoothPrinterService.boldOn);
    if (sale.discount > 0.005) {
      service.printText('Subtotal: PHP ${sale.total.toStringAsFixed(2)}\n');
      service.printText('Discount: PHP -${sale.discount.toStringAsFixed(2)}\n');
    }
    service.printText('TOTAL: PHP ${sale.paidTotal.toStringAsFixed(2)}\n');
    service.print(BluetoothPrinterService.boldOff);
    if (_isUtang(sale)) {
      service.printText('UTANG: PHP ${widget.amountPaid.toStringAsFixed(2)}\n');
      if (_utangCustomerName != null) {
        service.printText('Customer: $_utangCustomerName\n');
      }
      if (_utangBalanceAfter != null) {
        service.printText(
          'Utang Balance: PHP ${_utangBalanceAfter!.toStringAsFixed(2)}\n',
        );
      }
    } else {
      service.printText('PAID: PHP ${widget.amountPaid.toStringAsFixed(2)}\n');
      service.printText('CHANGE: PHP ${_changeFor(sale).toStringAsFixed(2)}\n');
    }
    if (_refundedTotal > 0.005) {
      service.printText(
        'Refunded: PHP -${_refundedTotal.toStringAsFixed(2)}\n',
      );
    }

    service.print(BluetoothPrinterService.alignLeft);
    var seller = sale.sellerName;
    if (seller.toLowerCase() == 'owner') seller = 'ROUZSEAN VARIETY STORE';
    service.printText('Seller: $seller\n');

    service.print(BluetoothPrinterService.alignCenter);
    service.printNewLine();
    service.printText('Thank you for shopping!\n');
    service.printText('Owner: Rouzsean\n');
    service.printNewLine();
    service.printNewLine();
    service.printNewLine();

    showToast(context, 'Receipt sent to printer');
  }

  String _itemQtyText(Sale sale, int index) {
    final item = sale.allLineItem[index];
    final p = item.product;
    var qty = item.quantity;
    var unit = '';
    if (p.isPack) {
      if (item.isPieceSale) {
        unit = 'Pc';
        qty = (qty * p.piecesPerPack).roundToDouble();
      } else {
        unit = 'Pk';
      }
    }
    final qtyStr = qty == qty.truncateToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
    if (p.isPack) return '$qtyStr${unit}x';
    return '${qtyStr}x';
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final sale = _sale;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _returnToSale();
      },
      child: Scaffold(
        backgroundColor: surface.bg,
        body: Column(
          children: [
            _header(context),
            Expanded(
              child: !_loaded || sale == null
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                      child: Center(child: _buildPaper(sale)),
                    ),
            ),
            _buttonBar(surface),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final sale = _sale;
    final canAdjust =
        _loaded && sale != null && sale.status == 'ENDED' && !sale.voided;
    return Container(
      decoration: BoxDecoration(
        gradient: AppGradients.brand,
        boxShadow: const [
          BoxShadow(
            color: Color(0x331E1B4B),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'RECEIPT OPTIONS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
              if (canAdjust) ...[const SizedBox(width: 8), _adjustButton()],
              const SizedBox(width: 14),
            ],
          ),
        ),
      ),
    );
  }

  Widget _adjustButton() {
    return Material(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _openAdjustments,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.assignment_return_rounded,
                color: Colors.white,
                size: 15,
              ),
              SizedBox(width: 5),
              Text(
                'VOID / REFUND',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buttonBar(AppSurface surface) {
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
                child: OutlinedButton(
                  onPressed: _returnToSale,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    foregroundColor: surface.text,
                    side: BorderSide(color: surface.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                  child: const Text('DONE'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PosButton(
                  label: 'PRINT RECEIPT',
                  icon: Icons.print_rounded,
                  color: AppColors.indigo,
                  height: 56,
                  onPressed: _printReceipt,
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaper(Sale sale) {
    final prefs = AppPrefs.instance;
    var seller = sale.sellerName;
    if (seller.toLowerCase() == 'owner') seller = 'ROUZSEAN VARIETY STORE';
    final method = sale.paymentMethod.isEmpty ? 'CASH' : sale.paymentMethod;

    const black = Colors.black;
    const stars = '********************************';
    const dashed = '--------------------------------';

    return Container(
      width: 330,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 6, color: AppColors.indigo),
          if (sale.voided)
            Container(
              margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFDC2626), width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '*** VOIDED ***',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Image.asset(AppAssets.logo, width: 76, height: 76),
                ),
                const SizedBox(height: 8),
                const Text(
                  'ROUZSEAN VARIETY STORE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: black,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  prefs.receiptAddress,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: black, fontSize: 12),
                ),
                if (!prefs.receiptHidePhone)
                  Text(
                    'Number: (${prefs.receiptPhone})',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: black, fontSize: 12),
                  ),
                const SizedBox(height: 8),
                const Text(
                  stars,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
                Text(
                  'TRX: #${sale.id}',
                  style: const TextStyle(fontSize: 12, color: black),
                ),
                Text(
                  sale.endTime ?? '',
                  style: const TextStyle(fontSize: 12, color: black),
                ),
                const Text(
                  dashed,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
                const Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        'QTY',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: black,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'ITEM',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: black,
                        ),
                      ),
                    ),
                    Text(
                      'PRICE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: black,
                      ),
                    ),
                  ],
                ),
                const Text(
                  dashed,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
                for (var i = 0; i < sale.allLineItem.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            _itemQtyText(sale, i),
                            style: const TextStyle(fontSize: 12, color: black),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            sale.allLineItem[i].product.name,
                            style: const TextStyle(fontSize: 12, color: black),
                          ),
                        ),
                        Text(
                          peso(sale.allLineItem[i].totalPriceAtSale),
                          style: const TextStyle(fontSize: 12, color: black),
                        ),
                      ],
                    ),
                  ),
                const Text(
                  dashed,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
                const SizedBox(height: 4),
                if (sale.discount > 0.005) ...[
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'SUBTOTAL',
                          style: TextStyle(color: black, fontSize: 13),
                        ),
                      ),
                      Text(
                        peso(sale.total),
                        style: const TextStyle(color: black, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'DISCOUNT',
                          style: TextStyle(color: black, fontSize: 13),
                        ),
                      ),
                      Text(
                        '-${peso(sale.discount)}',
                        style: const TextStyle(color: black, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'TOTAL',
                        style: TextStyle(
                          color: black,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      peso(sale.paidTotal),
                      style: const TextStyle(
                        color: black,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        method,
                        style: const TextStyle(color: black, fontSize: 14),
                      ),
                    ),
                    Text(
                      peso(widget.amountPaid),
                      style: const TextStyle(color: black, fontSize: 14),
                    ),
                  ],
                ),
                if (_isUtang(sale)) ...[
                  if (_utangCustomerName != null)
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'CUSTOMER',
                            style: TextStyle(color: black, fontSize: 14),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            _utangCustomerName!,
                            textAlign: TextAlign.right,
                            style: const TextStyle(color: black, fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  if (_utangBalanceAfter != null)
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'UTANG BALANCE',
                            style: TextStyle(color: black, fontSize: 14),
                          ),
                        ),
                        Text(
                          peso(_utangBalanceAfter!),
                          style: const TextStyle(color: black, fontSize: 14),
                        ),
                      ],
                    ),
                ] else
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'CHANGE',
                          style: TextStyle(color: black, fontSize: 14),
                        ),
                      ),
                      Text(
                        peso(_changeFor(sale)),
                        style: const TextStyle(color: black, fontSize: 14),
                      ),
                    ],
                  ),
                if (_refundedTotal > 0.005)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'REFUNDED',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '-${peso(_refundedTotal)}',
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  dashed,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
                Text(
                  'Seller: $seller',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: black, fontSize: 12),
                ),
                const SizedBox(height: 16),
                const Text(
                  'THANK YOU!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: black,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text(
                  'Please come again',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black, fontSize: 10),
                ),
                const SizedBox(height: 8),
                const Text(
                  stars,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: black),
                ),
              ],
            ),
          ),
          Container(height: 6, color: AppColors.indigo),
        ],
      ),
    );
  }
}
