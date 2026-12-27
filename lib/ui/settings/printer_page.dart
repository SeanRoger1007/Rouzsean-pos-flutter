import 'dart:async';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/prefs.dart';
import '../../services/printer_service.dart';
import '../../services/receipt_pdf.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';

class _PrinterEntry {
  _PrinterEntry(this.name, this.address, this.info);
  final String name;
  final String address;
  final String info;
}

/// Port of `PrinterActivity`: saved printer, Bluetooth discovery of bonded and
/// nearby devices, connect & test print, set as default, forget.
class PrinterPage extends StatefulWidget {
  const PrinterPage({super.key});

  @override
  State<PrinterPage> createState() => _PrinterPageState();
}

class _PrinterPageState extends State<PrinterPage> {
  List<_PrinterEntry> _devices = [];
  StreamSubscription<BtPrinterDevice>? _scanSubscription;
  String _paperSize = '58';

  @override
  void initState() {
    super.initState();
    _paperSize = AppPrefs.instance.printerPaperSize;
    _loadSavedPrinter();
  }

  /// PC / web: sends a small test page to the system print dialog.
  Future<void> _testPrintSystem() async {
    try {
      final bytes = await buildTestPagePdf(paperSize: _paperSize);
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Rouzsean_Test_Print',
      );
    } catch (_) {
      if (mounted) showToast(context, 'Printing failed');
    }
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    try {
      BluetoothPrinterService.instance.stopScan();
    } catch (_) {}
    super.dispose();
  }

  void _loadSavedPrinter() {
    final address = AppPrefs.instance.printerAddress;
    final name = AppPrefs.instance.printerName;
    if (address != null) {
      setState(() {
        _devices = [
          _PrinterEntry(name ?? address, address, 'Saved: $name\n$address'),
        ];
      });
    }
  }

  Future<void> _startDiscovery() async {
    final service = BluetoothPrinterService.instance;
    if (!service.isSupported) {
      showToast(context, 'Bluetooth not supported');
      return;
    }
    if (!await service.adapterEnabled()) {
      await service.requestEnable();
      return;
    }
    if (!mounted) return;

    setState(() => _devices = []);
    final bonded = await service.bondedDevices();
    if (!mounted) return;
    setState(() {
      _devices = [
        for (final d in bonded) _PrinterEntry(d.name, d.address, d.name),
      ];
    });

    await _scanSubscription?.cancel();
    _scanSubscription = service.scanResults.listen((device) {
      if (!mounted) return;
      if (_devices.any((e) => e.address == device.address)) return;
      setState(
        () => _devices = [
          ..._devices,
          _PrinterEntry(device.name, device.address, device.name),
        ],
      );
    });
    service.startScan();
    if (mounted) showToast(context, 'Scanning for devices...');
  }

  void _showHelp() {
    showMessageDialog(
      context,
      title: 'Receipt Printer',
      message:
          '1. Turn on your Bluetooth thermal printer and pair it in your device settings.\n'
          '2. Tap the + button to scan for nearby printers.\n'
          '3. Tap a printer to test it, then choose "Set as Default".',
      buttonLabel: 'Close',
    );
  }

  Future<void> _showOptions(_PrinterEntry entry) async {
    final choice = await showDialog<String>(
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
                    entry.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.address,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: surface.muted),
                  ),
                  const SizedBox(height: 16),
                  _optionTile(
                    ctx,
                    icon: Icons.print_rounded,
                    color: AppColors.cyan,
                    label: 'Connect & Test Print',
                    onTap: () => Navigator.of(ctx).pop('test'),
                  ),
                  const SizedBox(height: 8),
                  _optionTile(
                    ctx,
                    icon: Icons.star_rounded,
                    color: AppColors.success,
                    label: 'Set as Default',
                    onTap: () => Navigator.of(ctx).pop('default'),
                  ),
                  const SizedBox(height: 8),
                  _optionTile(
                    ctx,
                    icon: Icons.delete_outline_rounded,
                    color: AppColors.danger,
                    label: 'Forget',
                    onTap: () => Navigator.of(ctx).pop('forget'),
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
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'test':
        await _testPrint(entry);
      case 'default':
        await _savePrinter(entry);
      case 'forget':
        await _forgetPrinter();
    }
  }

  Widget _optionTile(
    BuildContext ctx, {
    required IconData icon,
    required Color color,
    required String label,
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
                size: 36,
                radius: 11,
                gradient: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: surface.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: surface.faint, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _testPrint(_PrinterEntry entry) async {
    final service = BluetoothPrinterService.instance;
    showToast(context, 'Connecting to ${entry.name}...');
    final success = await service.connect(entry.address);
    if (!mounted) return;
    if (success) {
      service.print(BluetoothPrinterService.reset);
      service.print(BluetoothPrinterService.alignCenter);
      service.print(BluetoothPrinterService.boldOn);
      service.printText('Rouzsean Variety Store\n');
      service.print(BluetoothPrinterService.boldOff);
      service.printText('--------------------------------\n');
      service.printText('Bluetooth Printer Test\n');
      service.printText('Status: WORKING\n');
      service.printText('--------------------------------\n');
      service.printNewLine();
      service.printNewLine();
      service.printNewLine();
      showToast(context, 'Test print sent!');
    } else {
      showToast(context, 'Failed to connect');
    }
  }

  Future<void> _savePrinter(_PrinterEntry entry) async {
    await AppPrefs.instance.savePrinter(entry.address, entry.name);
    if (!mounted) return;
    showToast(context, 'Printer saved as default');
    _loadSavedPrinter();
  }

  Future<void> _forgetPrinter() async {
    await AppPrefs.instance.forgetPrinter();
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    try {
      BluetoothPrinterService.instance.stopScan();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _devices = []);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final bluetooth = BluetoothPrinterService.instance.isSupported;

    return Scaffold(
      backgroundColor: surface.bg,
      appBar: PosAppBar(
        title: 'Printers',
        subtitle: bluetooth
            ? 'Bluetooth thermal printer'
            : 'System print dialog',
        leadingIcon: Icons.arrow_back_rounded,
        onLeadingTap: () => Navigator.of(context).maybePop(),
      ),
      body: bluetooth
          ? Stack(
              children: [
                Positioned.fill(
                  child: _devices.isEmpty
                      ? _buildEmptyState(surface)
                      : _buildList(surface),
                ),
                Positioned(
                  right: 20,
                  bottom: 20,
                  child: SafeArea(
                    child: Tooltip(
                      message: 'Scan for printers',
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          gradient: AppGradients.brandSoft,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.violet.withValues(alpha: 0.4),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: _startDiscovery,
                            child: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : _buildSystemPrint(surface),
    );
  }

  Widget _buildSystemPrint(AppSurface surface) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  gradient: AppGradients.brandSoft,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.violet.withValues(alpha: 0.3),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.print_rounded,
                  size: 48,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Print with your system printer',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Receipts open the system print dialog. Pick any installed '
                'receipt printer, or "Microsoft Print to PDF" / "Save as PDF" '
                'to keep a copy.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: surface.muted),
              ),
              const SizedBox(height: 20),
              SoftCard(
                padding: const EdgeInsets.all(16),
                radius: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'RECEIPT PAPER SIZE',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: surface.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    PosSegmented<String>(
                      height: 42,
                      items: const [
                        PosSegment('58', '58 mm', icon: Icons.receipt_rounded),
                        PosSegment(
                          '80',
                          '80 mm',
                          icon: Icons.receipt_long_rounded,
                        ),
                      ],
                      value: _paperSize,
                      color: AppColors.indigo,
                      onChanged: (value) {
                        setState(() => _paperSize = value);
                        AppPrefs.instance.printerPaperSize = value;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PosButton(
                label: 'PRINT TEST PAGE',
                icon: Icons.print_rounded,
                color: AppColors.indigo,
                height: 50,
                width: double.infinity,
                onPressed: _testPrintSystem,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppSurface surface) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                gradient: AppGradients.brandSoft,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.violet.withValues(alpha: 0.3),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.print_rounded,
                size: 58,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'You have no printers yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: surface.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Here you can connect your receipt printer.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: surface.muted),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _showHelp,
              child: const Text(
                'Learn more',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(AppSurface surface) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      itemCount: _devices.length,
      itemBuilder: (context, index) {
        final entry = _devices[index];
        final subtitle = entry.info.contains('\n')
            ? entry.info.substring(entry.info.indexOf('\n') + 1).trim()
            : entry.address;
        return SoftCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          radius: 16,
          onTap: () => _showOptions(entry),
          child: Row(
            children: [
              const IconBadge(
                icon: Icons.print_rounded,
                color: AppColors.indigo,
                size: 40,
                radius: 12,
                gradient: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: surface.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: surface.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: surface.faint, size: 22),
            ],
          ),
        );
      },
    );
  }
}
