import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/date_time_strategy.dart';
import '../domain/shift/shift_models.dart';
import 'receipt_pdf.dart' show receiptPaperFormat;

/// The built-in PDF fonts have no peso sign, so amounts print as "PHP 0.00"
/// exactly like the Bluetooth thermal printouts.
String _php(num value) => 'PHP ${(value == 0 ? 0 : value).toStringAsFixed(2)}';

const pw.EdgeInsets _pageMargin = pw.EdgeInsets.symmetric(
  horizontal: 4 * PdfPageFormat.mm,
  vertical: 5 * PdfPageFormat.mm,
);

/// Builds an X-reading or Z-reading report as a PDF sized to a 58 mm or 80 mm
/// roll, so it prints through the system print dialog on a PC or the browser.
Future<Uint8List> buildReadingPdf(
  ShiftReading reading, {
  required PdfPageFormat format,
}) async {
  final narrow = format.width < 70 * PdfPageFormat.mm;
  final base = narrow ? 7.5 : 9.0;
  final dashes = '-' * (narrow ? 32 : 48);
  final stars = '*' * (narrow ? 32 : 48);

  final normal = pw.TextStyle(fontSize: base, color: PdfColors.black);
  pw.TextStyle styleFor(ReadingLine line) {
    final color = switch (line.tone) {
      ReadingTone.good => PdfColors.green800,
      ReadingTone.bad => PdfColors.red800,
      ReadingTone.muted => PdfColors.grey700,
      ReadingTone.normal => PdfColors.black,
    };
    return pw.TextStyle(
      fontSize: line.strong ? base + 1 : base,
      fontWeight: line.strong ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    );
  }

  pw.Widget pair(String label, String value, pw.TextStyle style) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 0.6),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: pw.Text(label, style: style)),
          pw.SizedBox(width: 6),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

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

  final children = <pw.Widget>[
    full(
      'ROUZSEAN VARIETY STORE',
      style: pw.TextStyle(fontSize: base + 3, fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 3),
    full(
      reading.isFinal ? 'Z-READING' : 'X-READING',
      style: pw.TextStyle(fontSize: base + 2, fontWeight: pw.FontWeight.bold),
    ),
    full(
      reading.isFinal
          ? 'Shift closed - final report'
          : 'Shift still open - totals so far',
      style: pw.TextStyle(fontSize: base - 1, color: PdfColors.grey700),
    ),
    pw.SizedBox(height: 3),
    full(stars),
    pw.SizedBox(height: 2),
    pair('Shift #', '${reading.shiftId}', normal),
    pair('Opened', reading.openedAt, normal),
    pair(reading.isFinal ? 'Closed' : 'As of', reading.asOf, normal),
    pair('Cashier', reading.cashier, normal),
    if (reading.isFinal && reading.closedBy.isNotEmpty)
      pair('Closed by', reading.closedBy, normal),
    full(dashes),
  ];

  for (final block in buildReadingBlocks(reading)) {
    children.add(
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4, bottom: 2),
        child: pw.Text(
          block.title,
          style: pw.TextStyle(fontSize: base, fontWeight: pw.FontWeight.bold),
        ),
      ),
    );
    for (final line in block.lines) {
      final style = styleFor(line);
      final value = line.amount != null
          ? _php(line.amount!)
          : (line.text ?? '');
      children.add(pair(line.label, value, style));
    }
    children.add(full(dashes));
  }

  if (reading.notes.trim().isNotEmpty) {
    children.add(
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 2, bottom: 2),
        child: pw.Text(
          'NOTES',
          style: pw.TextStyle(fontSize: base, fontWeight: pw.FontWeight.bold),
        ),
      ),
    );
    children.add(full(reading.notes.trim(), align: pw.TextAlign.left));
    children.add(pw.SizedBox(height: 3));
  }

  children.add(full(stars));
  children.add(pw.SizedBox(height: 2));
  children.add(
    full(
      reading.isFinal
          ? 'Keep this Z-reading for your records.'
          : 'Not final - close the shift for the Z-reading.',
      style: pw.TextStyle(fontSize: base - 1, color: PdfColors.grey700),
    ),
  );
  children.add(
    full(
      'Printed: ${DateTimeStrategy.getCurrentTime()}',
      style: pw.TextStyle(fontSize: base - 1, color: PdfColors.grey700),
    ),
  );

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

/// Paper format helper kept next to the builder for callers.
PdfPageFormat readingPaperFormat(String paperSize) =>
    receiptPaperFormat(paperSize);
