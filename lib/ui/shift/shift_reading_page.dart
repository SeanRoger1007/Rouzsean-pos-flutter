import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/formatters.dart';
import '../../core/prefs.dart';
import '../../domain/shift/shift_controller.dart';
import '../../domain/shift/shift_models.dart';
import '../../services/printer_service.dart';
import '../../services/reading_pdf.dart';
import '../../services/receipt_pdf.dart' show receiptPaperFormat;
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';

/// X-reading (live, shift still open) or Z-reading (frozen at shift close).
class ShiftReadingPage extends StatefulWidget {
  const ShiftReadingPage({super.key, required this.shift, this.initialReading});

  final Shift shift;

  /// The Z-reading just produced by closing [shift]; shown as-is instead of
  /// being recomputed from the (now stale) open [shift] object.
  final ShiftReading? initialReading;

  @override
  State<ShiftReadingPage> createState() => _ShiftReadingPageState();
}

class _ShiftReadingPageState extends State<ShiftReadingPage> with PosPageState {
  ShiftReading? _reading;
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final frozen = widget.initialReading;
    if (frozen != null) {
      if (!_loaded && mounted) {
        setState(() {
          _reading = frozen;
          _loaded = true;
        });
      }
      return;
    }
    final token = beginLoad();
    try {
      final reading = await ShiftController.instance.readingFor(widget.shift);
      if (!isCurrent(token)) return;
      setState(() {
        _reading = reading;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('ShiftReadingPage reload failed: $e');
    }
  }

  Future<void> _print() async {
    final reading = _reading;
    if (reading == null) return;
    if (BluetoothPrinterService.instance.isSupported) {
      await _printToBluetooth(reading);
    } else {
      await _printToSystem(reading);
    }
  }

  Future<void> _printToSystem(ShiftReading reading) async {
    try {
      final bytes = await buildReadingPdf(
        reading,
        format: receiptPaperFormat(AppPrefs.instance.printerPaperSize),
      );
      final name =
          '${reading.isFinal ? 'Z_Reading' : 'X_Reading'}_${reading.shiftId}';
      final ok = await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: name,
      );
      if (!ok && mounted) showToast(context, 'Printing cancelled');
    } catch (_) {
      if (mounted) showToast(context, 'Printing failed');
    }
  }

  Future<void> _printToBluetooth(ShiftReading reading) async {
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
    if (!success) {
      showToast(context, 'Printing failed: could not connect');
      return;
    }
    _performBluetoothPrint(service, reading);
  }

  void _performBluetoothPrint(BluetoothPrinterService service, ShiftReading r) {
    String money(num v) => 'PHP ${(v == 0 ? 0 : v).toStringAsFixed(2)}';
    void line(String label, String value) {
      service.printText('${label.padRight(20)}${value.padLeft(12)}\n');
    }

    service.print(BluetoothPrinterService.reset);
    service.print(BluetoothPrinterService.alignCenter);
    service.print(BluetoothPrinterService.boldOn);
    service.print(BluetoothPrinterService.sizeLarge);
    service.printText('ROUZSEAN\n');
    service.printText('VARIETY STORE\n');
    service.print(BluetoothPrinterService.sizeNormal);
    service.printText(r.isFinal ? 'Z-READING\n' : 'X-READING\n');
    service.print(BluetoothPrinterService.boldOff);
    service.print(BluetoothPrinterService.alignLeft);
    service.printText('--------------------------------\n');
    service.printText('Shift #${r.shiftId}\n');
    service.printText('Opened: ${r.openedAt}\n');
    service.printText('${r.isFinal ? 'Closed' : 'As of'}: ${r.asOf}\n');
    service.printText('Cashier: ${r.cashier}\n');
    if (r.isFinal && r.closedBy.isNotEmpty) {
      service.printText('Closed by: ${r.closedBy}\n');
    }
    for (final block in buildReadingBlocks(r)) {
      service.printText('--------------------------------\n');
      service.print(BluetoothPrinterService.boldOn);
      service.printText('${block.title}\n');
      service.print(BluetoothPrinterService.boldOff);
      for (final entry in block.lines) {
        final value = entry.amount != null
            ? money(entry.amount!)
            : (entry.text ?? '');
        if (entry.strong) service.print(BluetoothPrinterService.boldOn);
        line(entry.label, value);
        if (entry.strong) service.print(BluetoothPrinterService.boldOff);
      }
    }
    if (r.notes.trim().isNotEmpty) {
      service.printText('--------------------------------\n');
      service.printText('NOTES: ${r.notes.trim()}\n');
    }
    service.print(BluetoothPrinterService.alignCenter);
    service.printNewLine();
    service.printText(
      r.isFinal ? 'Keep this Z-reading.\n' : 'Not final - shift still open.\n',
    );
    service.printNewLine();
    service.printNewLine();
    service.printNewLine();
    showToast(context, 'Report sent to printer');
  }

  Color _toneColor(AppSurface surface, ReadingTone tone) => switch (tone) {
    ReadingTone.good =>
      surface.isDark ? const Color(0xFF34D399) : AppColors.success,
    ReadingTone.bad => AppColors.danger,
    ReadingTone.muted => surface.muted,
    ReadingTone.normal => surface.text,
  };

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final reading = _reading;

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: PosBackBar(
        title: reading?.isFinal == true ? 'Z-Reading' : 'X-Reading',
      ),
      body: !_loaded || reading == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heroCard(surface, reading),
                  const SizedBox(height: 10),
                  for (final block in buildReadingBlocks(reading)) ...[
                    _blockCard(surface, block),
                    const SizedBox(height: 10),
                  ],
                  if (reading.notes.trim().isNotEmpty) ...[
                    _notesCard(surface, reading.notes.trim()),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    reading.isFinal
                        ? 'Shift closed. This Z-reading is saved in the shift '
                              'history.'
                        : 'X-reading only. The shift is still open - close '
                              'the shift for the final Z-reading.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: surface.muted),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: surface.card,
          border: Border(top: BorderSide(color: surface.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: PosButton(
              label: 'PRINT READING',
              icon: Icons.print_rounded,
              color: AppColors.indigo,
              height: 52,
              width: double.infinity,
              onPressed: _reading == null ? null : _print,
              textStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heroCard(AppSurface surface, ShiftReading r) {
    final accent = r.isFinal ? AppColors.emerald : AppColors.indigo;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: r.isFinal
                    ? Icons.lock_rounded
                    : Icons.receipt_long_rounded,
                color: accent,
                size: 44,
                radius: 13,
                gradient: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.isFinal ? 'Z-READING' : 'X-READING',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: surface.text,
                      ),
                    ),
                    Text(
                      'Shift #${r.shiftId}',
                      style: TextStyle(fontSize: 12.5, color: surface.muted),
                    ),
                  ],
                ),
              ),
              PillChip(
                label: r.isFinal ? 'FINAL' : 'MID-SHIFT',
                color: r.isFinal ? AppColors.success : AppColors.amber,
                fontSize: 10,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _infoRow(surface, 'Cashier', r.cashier),
          _infoRow(surface, 'Opened', r.openedAt),
          _infoRow(surface, r.isFinal ? 'Closed' : 'As of', r.asOf),
          if (r.isFinal && r.closedBy.isNotEmpty)
            _infoRow(surface, 'Closed by', r.closedBy),
        ],
      ),
    );
  }

  Widget _infoRow(AppSurface surface, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: surface.muted),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: surface.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _blockCard(AppSurface surface, ReadingBlock block) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            block.title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: surface.muted,
            ),
          ),
          const SizedBox(height: 6),
          Divider(height: 1, color: surface.border),
          const SizedBox(height: 4),
          for (final line in block.lines) _lineRow(surface, line),
        ],
      ),
    );
  }

  Widget _lineRow(AppSurface surface, ReadingLine line) {
    final value = line.amount != null ? peso(line.amount!) : (line.text ?? '');
    final color = _toneColor(surface, line.tone);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              line.label,
              style: TextStyle(
                fontSize: line.strong ? 13.5 : 13,
                fontWeight: line.strong ? FontWeight.w800 : FontWeight.w500,
                color: line.tone == ReadingTone.muted
                    ? surface.muted
                    : surface.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: line.strong ? 14.5 : 13,
              fontWeight: line.strong ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _notesCard(AppSurface surface, String notes) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'NOTES',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: surface.muted,
            ),
          ),
          const SizedBox(height: 6),
          Text(notes, style: TextStyle(fontSize: 13, color: surface.text)),
        ],
      ),
    );
  }
}
