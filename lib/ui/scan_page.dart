import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'theme.dart';
import 'widgets/common.dart';

/// Barcode scanner (replacement for ZXing's `IntentIntegrator` capture
/// activity). Pops with the scanned barcode string, or null when cancelled.
///
/// Uses `mobile_scanner` on Android / iOS / macOS / web. On platforms without
/// camera scanning (Windows, Linux) it falls back to manual barcode entry.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  static Future<String?> scan(BuildContext context) {
    return Navigator.of(
      context,
    ).push<String>(MaterialPageRoute<String>(builder: (_) => const ScanPage()));
  }

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  MobileScannerController? _controller;
  final TextEditingController _manualController = TextEditingController();
  bool _handled = false;

  bool get _cameraScannerSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    if (_cameraScannerSupported) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        autoStart: true,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    final value = capture.barcodes.isEmpty
        ? null
        : capture.barcodes.first.rawValue;
    if (value == null || value.isEmpty) return;
    _handled = true;
    await _controller?.stop();
    if (mounted) Navigator.of(context).pop(value);
  }

  void _submitManual() {
    final value = _manualController.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: PosBackBar(
        title: 'Scan a barcode',
        backgroundColor: AppColors.primaryBlue,
      ),
      body: (_controller == null)
          ? _buildManualEntry(
              'Camera scanning is not available on this device.\nEnter the barcode manually.',
            )
          : MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _buildManualEntry(
                'Camera unavailable (${error.errorCode.name}).\nEnter the barcode manually.',
              ),
            ),
    );
  }

  Widget _buildManualEntry(String message) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_scanner, color: Colors.white70, size: 64),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _manualController,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Barcode',
                hintStyle: TextStyle(color: Colors.white54),
                filled: true,
                fillColor: Color(0xFF1A1A1A),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submitManual(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: PosButton(
                label: 'OK',
                color: AppColors.lightBlue,
                height: 48,
                onPressed: _submitManual,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
