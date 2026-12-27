import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/date_time_strategy.dart';
import '../core/formatters.dart';
import '../domain/inventory/line_item.dart';
import '../domain/sale/sale.dart';

/// Everything printed on a receipt, shared by the PDF / system print path.
class ReceiptPdfData {
  ReceiptPdfData({
    required this.sale,
    required this.amountPaid,
    required this.isUtang,
    this.customerName,
    this.balanceAfter,
    this.refundedTotal = 0,
    required this.address,
    required this.phone,
    required this.hidePhone,
  });

  final Sale sale;
  final double amountPaid;
  final bool isUtang;
  final String? customerName;
  final double? balanceAfter;
  final double refundedTotal;
  final String address;
  final String phone;
  final bool hidePhone;

  double get change => math.max(0, amountPaid - sale.paidTotal);
}

/// Paper format for the saved paper-size preference ('58' or '80' mm).
PdfPageFormat receiptPaperFormat(String paperSize) =>
    paperSize == '80' ? PdfPageFormat.roll80 : PdfPageFormat.roll57;

/// The PDF's built-in fonts have no peso sign, so amounts print as "PHP 0.00"
/// exactly like the Bluetooth thermal receipts.
String _money(num value) => 'PHP ${value.toStringAsFixed(2)}';

String _qtyText(LineItem item) {
  final p = item.product;
  var qty = item.quantity;
  if (p.isPack) {
    if (item.isPieceSale) {
      qty = (qty * p.piecesPerPack).roundToDouble();
      return '${formatQty(qty)}Pcx';
    }
    return '${formatQty(qty)}Pkx';
  }
  return '${formatQty(qty)}x';
}

const pw.EdgeInsets _pageMargin = pw.EdgeInsets.symmetric(
  horizontal: 4 * PdfPageFormat.mm,
  vertical: 5 * PdfPageFormat.mm,
);

/// Builds a receipt as a PDF sized to a 58mm or 80mm roll, so it can be sent
/// to any printer through the system print dialog on a PC.
Future<Uint8List> buildReceiptPdf(
  ReceiptPdfData data, {
  required PdfPageFormat format,
}) async {
  final sale = data.sale;
  final narrow = format.width < 70 * PdfPageFormat.mm;
  final base = narrow ? 7.5 : 9.0;
  final dashCount = narrow ? 32 : 48;
  final stars = '*' * dashCount;
  final dashed = '-' * dashCount;

  final normal = pw.TextStyle(fontSize: base, color: PdfColors.black);
  final bold = pw.TextStyle(
    fontSize: base,
    fontWeight: pw.FontWeight.bold,
    color: PdfColors.black,
  );
  final muted = pw.TextStyle(fontSize: base - 1, color: PdfColors.grey700);
  final redBold = pw.TextStyle(
    fontSize: base,
    fontWeight: pw.FontWeight.bold,
    color: PdfColors.red800,
  );
  final totalStyle = pw.TextStyle(
    fontSize: base + 3,
    fontWeight: pw.FontWeight.bold,
    color: PdfColors.black,
  );

  var seller = sale.sellerName;
  if (seller.toLowerCase() == 'owner') seller = 'ROUZSEAN VARIETY STORE';
  final method = sale.paymentMethod.isEmpty ? 'CASH' : sale.paymentMethod;

  pw.Widget full(
    String text, {
    pw.TextStyle? style,
    pw.TextAlign align = pw.TextAlign.center,
  }) {
    return pw.SizedBox(
      width: double.infinity,
      child: pw.Text(text, style: style ?? normal, textAlign: align),
    );
  }

  pw.Widget pair(String label, String value, {pw.TextStyle? style}) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: pw.Text(label, style: style ?? normal)),
        pw.SizedBox(width: 8),
        pw.Text(value, style: style ?? normal),
      ],
    );
  }

  final children = <pw.Widget>[
    full(
      'ROUZSEAN VARIETY STORE',
      style: pw.TextStyle(fontSize: base + 4, fontWeight: pw.FontWeight.bold),
    ),
    if (data.address.trim().isNotEmpty) full(data.address.trim(), style: muted),
    if (!data.hidePhone && data.phone.trim().isNotEmpty)
      full('Tel: ${data.phone.trim()}', style: muted),
    pw.SizedBox(height: 3),
    full(stars),
    pw.SizedBox(height: 2),
    if (sale.voided)
      pw.Container(
        margin: const pw.EdgeInsets.symmetric(vertical: 4),
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.red800, width: 1.4),
        ),
        child: pw.Center(
          child: pw.Text(
            '*** VOIDED ***',
            style: pw.TextStyle(
              fontSize: base + 2,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.red800,
            ),
          ),
        ),
      ),
    full('TRX: #${sale.id}', align: pw.TextAlign.left),
    full(sale.endTime ?? '', align: pw.TextAlign.left),
    full(dashed),
    pw.SizedBox(height: 2),
    pw.Row(
      children: [
        pw.SizedBox(
          width: narrow ? 34 : 44,
          child: pw.Text('QTY', style: bold),
        ),
        pw.Expanded(child: pw.Text('ITEM', style: bold)),
        pw.Text('PRICE', style: bold),
      ],
    ),
    full(dashed),
    for (final item in sale.allLineItem)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: narrow ? 34 : 44,
              child: pw.Text(_qtyText(item), style: normal),
            ),
            pw.Expanded(child: pw.Text(item.product.name, style: normal)),
            pw.SizedBox(width: 6),
            pw.Text(_money(item.totalPriceAtSale), style: normal),
          ],
        ),
      ),
    full(dashed),
    pw.SizedBox(height: 3),
    if (sale.discount > 0.005) ...[
      pair('SUBTOTAL', _money(sale.total)),
      pair('DISCOUNT', '-${_money(sale.discount)}'),
      pw.SizedBox(height: 2),
    ],
    pair('TOTAL', _money(sale.paidTotal), style: totalStyle),
    pw.SizedBox(height: 2),
    pair(data.isUtang ? 'UTANG' : method, _money(data.amountPaid)),
    if (data.isUtang) ...[
      if (data.customerName != null) pair('CUSTOMER', data.customerName!),
      if (data.balanceAfter != null)
        pair('UTANG BALANCE', _money(data.balanceAfter!)),
    ] else
      pair('CHANGE', _money(data.change)),
    if (data.refundedTotal > 0.005) ...[
      pw.SizedBox(height: 2),
      pair('REFUNDED', '-${_money(data.refundedTotal)}', style: redBold),
    ],
    pw.SizedBox(height: 4),
    full(dashed),
    full('Seller: $seller', style: normal),
    pw.SizedBox(height: 8),
    full(
      'THANK YOU!',
      style: pw.TextStyle(fontSize: base + 1.5, fontWeight: pw.FontWeight.bold),
    ),
    full('Please come again', style: muted),
    pw.SizedBox(height: 3),
    full(stars),
  ];

  // A single page with an infinite-height roll format: the pdf package sizes
  // the page to the receipt content.
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: format,
      margin: _pageMargin,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        mainAxisSize: pw.MainAxisSize.min,
        children: children,
      ),
    ),
  );
  return doc.save();
}

/// Small test page printed from the Printers screen on PC / web.
Future<Uint8List> buildTestPagePdf({required String paperSize}) async {
  final format = receiptPaperFormat(paperSize);
  final narrow = format.width < 70 * PdfPageFormat.mm;
  final base = narrow ? 9.0 : 11.0;
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: format,
      margin: _pageMargin,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Center(
            child: pw.Text(
              'ROUZSEAN VARIETY STORE',
              style: pw.TextStyle(
                fontSize: base + 3,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text('Print Test Page', style: pw.TextStyle(fontSize: base)),
          pw.Text(
            'Status: WORKING',
            style: pw.TextStyle(fontSize: base, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('Paper: $paperSize mm', style: pw.TextStyle(fontSize: base)),
          pw.Text(
            DateTimeStrategy.getCurrentTime(),
            style: pw.TextStyle(fontSize: base),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            '*' * (narrow ? 32 : 48),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: base),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}
