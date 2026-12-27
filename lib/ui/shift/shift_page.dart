import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/formatters.dart';
import '../../domain/capital/capital_controller.dart';
import '../../domain/security/pin_controller.dart';
import '../../domain/shift/shift_controller.dart';
import '../../domain/shift/shift_models.dart';
import '../../domain/staff/staff_controller.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pos_page_state.dart';
import 'shift_reading_page.dart';

/// Shift screen: open a shift with an opening float, view an X-reading or
/// close the shift for a Z-reading, and browse closed Z-readings.
class ShiftPage extends StatefulWidget {
  const ShiftPage({super.key});

  @override
  State<ShiftPage> createState() => _ShiftPageState();
}

class _ShiftPageState extends State<ShiftPage> with PosPageState {
  Shift? _openShift;
  ShiftReading? _reading;
  List<Shift> _history = [];
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final controller = ShiftController.instance;
      final open = await controller.getOpenShift();
      ShiftReading? reading;
      if (open != null) {
        reading = await controller.readingFor(open);
      }
      final history = await controller.getClosedShifts();
      if (!isCurrent(token)) return;
      setState(() {
        _openShift = open;
        _reading = reading;
        _history = history;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('ShiftPage reload failed: $e');
    }
  }

  Future<void> _startShift() async {
    final shift = await showDialog<Shift>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _OpenShiftDialog(),
    );
    if (shift != null && mounted) app.refreshAll();
  }

  Future<void> _closeShift(Shift shift) async {
    final reading = await showDialog<ShiftReading>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CloseShiftDialog(shift: shift),
    );
    if (reading == null || !mounted) return;
    app.refreshAll();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShiftReadingPage(shift: shift, initialReading: reading),
      ),
    );
  }

  Future<void> _viewReading(Shift shift) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ShiftReadingPage(shift: shift)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return Material(
      color: surface.bg,
      child: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_openShift != null)
                    _openShiftCard(surface, _openShift!, _reading)
                  else
                    _noShiftCard(surface),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Z-READING HISTORY',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: surface.muted,
                          ),
                        ),
                      ),
                      if (_history.isNotEmpty)
                        Text(
                          '${_history.length} closed',
                          style: TextStyle(fontSize: 12, color: surface.muted),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    SoftCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'No closed shifts yet. Closing a shift saves its '
                        'Z-reading here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: surface.muted),
                      ),
                    )
                  else
                    for (final shift in _history) _historyCard(surface, shift),
                ],
              ),
            ),
    );
  }

  Widget _noShiftCard(AppSurface surface) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      radius: 20,
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              gradient: AppGradients.brandSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.point_of_sale_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No shift open',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: surface.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Open a shift to track the drawer, sales by payment method and '
            'GCash for this shift. Close it later with a counted cash drawer '
            'to get the Z-reading.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: surface.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          PosButton(
            key: const Key('shift-open-button'),
            label: 'OPEN SHIFT',
            icon: Icons.play_arrow_rounded,
            color: AppColors.indigo,
            height: 52,
            width: double.infinity,
            onPressed: _startShift,
            textStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _openShiftCard(AppSurface surface, Shift shift, ShiftReading? r) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.emerald,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'SHIFT OPEN',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    color: surface.isDark
                        ? const Color(0xFF34D399)
                        : AppColors.success,
                  ),
                ),
              ),
              PillChip(
                label: 'Shift #${shift.id}',
                color: AppColors.indigo,
                fontSize: 10,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            shift.openedBy,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: surface.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Opened ${shift.openedAt}',
            style: TextStyle(fontSize: 12.5, color: surface.muted),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: surface.border),
          const SizedBox(height: 6),
          if (r != null) ...[
            _statRow(surface, 'Opening float', peso(r.openingCash)),
            _statRow(surface, 'Cash sales', peso(r.totals.cashSales)),
            _statRow(surface, 'GCash sales', peso(r.totals.gcashSales)),
            _statRow(surface, 'Utang sales', peso(r.totals.utangSales)),
            _statRow(surface, 'Net sales', peso(r.netSales), strong: true),
            _statRow(
              surface,
              'Expected cash in drawer',
              peso(r.expectedCash),
              strong: true,
            ),
          ],
          const SizedBox(height: 14),
          PosButton(
            key: const Key('shift-x-reading'),
            label: 'X-READING',
            icon: Icons.receipt_long_rounded,
            color: AppColors.indigo,
            height: 50,
            width: double.infinity,
            onPressed: () => _viewReading(shift),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 10),
          PosButton(
            key: const Key('shift-close-button'),
            label: 'CLOSE SHIFT',
            icon: Icons.lock_rounded,
            color: AppColors.rose,
            height: 50,
            width: double.infinity,
            onPressed: () => _closeShift(shift),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'X-reading shows the totals so far without closing. Closing the '
            'shift counts the drawer and saves the Z-reading.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: surface.muted),
          ),
        ],
      ),
    );
  }

  Widget _statRow(
    AppSurface surface,
    String label,
    String value, {
    bool strong = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: strong ? 13.5 : 13,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                color: surface.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: strong ? 14.5 : 13,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: surface.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyCard(AppSurface surface, Shift shift) {
    final variance = shift.variance;
    Widget? varianceChip;
    if (variance != null) {
      if (variance.abs() <= 0.005) {
        varianceChip = const PillChip(
          label: 'BALANCED',
          color: AppColors.success,
          fontSize: 9,
        );
      } else if (variance > 0) {
        varianceChip = PillChip(
          label: 'OVER ${peso(variance)}',
          color: AppColors.amber,
          fontSize: 9,
        );
      } else {
        varianceChip = PillChip(
          label: 'SHORT ${peso(-variance)}',
          color: AppColors.danger,
          fontSize: 9,
        );
      }
    }
    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      radius: 16,
      onTap: () => _viewReading(shift),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.lock_rounded,
            color: AppColors.emerald,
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
                  'Shift #${shift.id} · ${shift.openedBy}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: surface.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _shiftTimeRange(shift.openedAt, shift.closedAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: surface.muted),
                ),
                if (varianceChip != null) ...[
                  const SizedBox(height: 5),
                  varianceChip,
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                peso(shift.totalSales),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'net sales',
                style: TextStyle(fontSize: 10.5, color: surface.muted),
              ),
            ],
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: surface.faint, size: 22),
        ],
      ),
    );
  }
}

/// Compact "opened → closed" label for history cards: drops the repeated
/// date and the seconds so it fits the card width.
String _shiftTimeRange(String openedAt, String? closedAt) {
  if (closedAt == null || closedAt.isEmpty) return openedAt;
  final a = openedAt.split(' ');
  final b = closedAt.split(' ');
  if (a.length != 2 || b.length != 2) return '$openedAt → $closedAt';
  String hm(String t) => t.length >= 5 ? t.substring(0, 5) : t;
  if (a[0] == b[0]) return '${a[0]} ${hm(a[1])} → ${hm(b[1])}';
  String md(String d) => d.length >= 10 ? d.substring(5) : d;
  return '${md(a[0])} ${hm(a[1])} → ${md(b[0])} ${hm(b[1])}';
}

Widget _dialogLabel(AppSurface surface, String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: surface.muted,
      ),
    ),
  );
}

/// Opens a shift: pick the cashier on duty and enter the opening float.
class _OpenShiftDialog extends StatefulWidget {
  const _OpenShiftDialog();

  @override
  State<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends State<_OpenShiftDialog> {
  final TextEditingController _floatController = TextEditingController();
  List<String> _cashiers = const ['Owner'];
  int _cashierIndex = 0;
  double _register = 0;
  double _gcash = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final capital = CapitalController.instance;
      final register = await capital.getStoreCash();
      final gcash = await capital.getGcashBalance();
      final staff = await StaffController.instance.getAllStaff();
      if (!mounted) return;
      setState(() {
        _register = register;
        _gcash = gcash;
        _cashiers = ['Owner', ...staff.map((s) => s.name)];
        _floatController.text = (register > 0 ? register : 0.0).toStringAsFixed(
          2,
        );
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load the shift data.';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy || _loading) return;
    final amount = double.tryParse(_floatController.text.trim());
    if (amount == null || amount.isNaN || amount < 0) {
      setState(() => _error = 'Enter a valid opening float.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shift = await ShiftController.instance.openShift(
        openedBy: _cashiers[_cashierIndex],
        openingCash: amount,
      );
      if (!mounted) return;
      if (shift == null) {
        setState(() {
          _busy = false;
          _error = 'A shift is already open.';
        });
        return;
      }
      Navigator.of(context).pop(shift);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not open the shift.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const IconBadge(
                          icon: Icons.point_of_sale_rounded,
                          color: AppColors.indigo,
                          size: 46,
                          radius: 14,
                          gradient: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Open Shift',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: surface.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _dialogLabel(surface, 'Cashier on Duty:'),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: surface.field,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: surface.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const Key('shift-cashier-dropdown'),
                          isExpanded: true,
                          value: _cashierIndex,
                          dropdownColor: surface.card,
                          style: TextStyle(
                            color: surface.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          iconEnabledColor: surface.muted,
                          items: [
                            for (var i = 0; i < _cashiers.length; i++)
                              DropdownMenuItem<int>(
                                value: i,
                                child: Text(_cashiers[i]),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) =>
                                    setState(() => _cashierIndex = value ?? 0),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _dialogLabel(surface, 'Opening Float (cash in drawer):'),
                    TextField(
                      key: const Key('shift-float-field'),
                      controller: _floatController,
                      enabled: !_busy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      style: TextStyle(color: surface.text, fontSize: 15),
                      decoration: surface
                          .inputDecoration(
                            hint: 'e.g. 1000',
                            icon: Icons.payments_rounded,
                          )
                          .copyWith(prefixText: '₱ '),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Cash Register now: ${peso(_register)}  ·  '
                      'GCash: ${peso(_gcash)}',
                      style: TextStyle(fontSize: 11.5, color: surface.muted),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              foregroundColor: surface.muted,
                              side: BorderSide(color: surface.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: PosButton(
                            key: const Key('shift-open-confirm'),
                            label: 'OPEN SHIFT',
                            icon: Icons.play_arrow_rounded,
                            color: AppColors.indigo,
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            onPressed: _busy ? null : _submit,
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

/// Closes the open shift: shows the expected cash, asks for the counted
/// drawer and saves the Z-reading (after the staff PIN when PINs are in use).
class _CloseShiftDialog extends StatefulWidget {
  const _CloseShiftDialog({required this.shift});

  final Shift shift;

  @override
  State<_CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends State<_CloseShiftDialog> {
  final TextEditingController _countedController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  ShiftReading? _reading;
  bool _updateRegister = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _countedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final reading = await ShiftController.instance.readingFor(widget.shift);
      if (!mounted) return;
      setState(() => _reading = reading);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load the shift totals.');
      }
    }
  }

  double? get _variance {
    final reading = _reading;
    final counted = double.tryParse(_countedController.text.trim());
    if (reading == null || counted == null || counted.isNaN) return null;
    return counted - reading.expectedCash;
  }

  Future<void> _submit() async {
    if (_busy || _reading == null) return;
    final counted = double.tryParse(_countedController.text.trim());
    if (counted == null || counted.isNaN || counted < 0) {
      setState(() => _error = 'Enter a valid counted cash amount.');
      return;
    }
    var closedBy = widget.shift.openedBy;
    if (await PinController.instance.canSatisfy(PinAction.closeShift)) {
      if (!mounted) return;
      final holder = await showPinPrompt(context, action: PinAction.closeShift);
      if (holder == null) return;
      closedBy = holder.name;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ShiftController.instance.closeShift(
      shift: widget.shift,
      closedBy: closedBy,
      countedCash: counted,
      notes: _notesController.text,
      updateRegister: _updateRegister,
    );
    if (!mounted) return;
    final reading = result.reading;
    if (reading == null) {
      setState(() {
        _busy = false;
        _error = result.error ?? 'Could not close the shift.';
      });
      return;
    }
    Navigator.of(context).pop(reading);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final reading = _reading;
    final variance = _variance;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.lock_rounded,
                    color: AppColors.rose,
                    size: 46,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Close Shift (Z-Reading)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: surface.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (reading == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: surface.field,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: surface.border),
                  ),
                  child: Column(
                    children: [
                      _summaryRow(
                        surface,
                        'Expected cash in drawer',
                        peso(reading.expectedCash),
                        strong: true,
                      ),
                      _summaryRow(
                        surface,
                        'Opening float',
                        peso(reading.openingCash),
                      ),
                      _summaryRow(
                        surface,
                        'Net cash sales',
                        peso(reading.netCashSales),
                      ),
                      _summaryRow(
                        surface,
                        'Other cash movements',
                        peso(reading.cashRegisterDelta - reading.netCashSales),
                      ),
                      _summaryRow(
                        surface,
                        'Transactions',
                        '${reading.totals.salesCount}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _dialogLabel(surface, 'Counted Cash in Drawer:'),
                TextField(
                  key: const Key('shift-counted-field'),
                  controller: _countedController,
                  autofocus: true,
                  enabled: !_busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  style: TextStyle(color: surface.text, fontSize: 15),
                  decoration: surface
                      .inputDecoration(
                        hint: reading.expectedCash.toStringAsFixed(2),
                        icon: Icons.payments_rounded,
                      )
                      .copyWith(prefixText: '₱ '),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 6),
                _variancePreview(surface, variance),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 30,
                      height: 30,
                      child: Checkbox(
                        key: const Key('shift-update-register'),
                        value: _updateRegister,
                        onChanged: _busy
                            ? null
                            : (value) => setState(
                                () => _updateRegister = value ?? false,
                              ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: _busy
                            ? null
                            : () => setState(
                                () => _updateRegister = !_updateRegister,
                              ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Set Cash Register to counted cash',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: surface.text,
                              ),
                            ),
                            Text(
                              'When over or short, update the Cash Register to '
                              'what was counted.',
                              style: TextStyle(
                                fontSize: 11,
                                color: surface.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _dialogLabel(surface, 'Notes (optional):'),
                TextField(
                  key: const Key('shift-notes-field'),
                  controller: _notesController,
                  enabled: !_busy,
                  maxLines: 2,
                  style: TextStyle(color: surface.text, fontSize: 14),
                  decoration: surface.inputDecoration(
                    hint: 'e.g. short for change',
                    icon: Icons.notes_rounded,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.danger,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          foregroundColor: surface.muted,
                          side: BorderSide(color: surface.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: PosButton(
                        key: const Key('shift-close-confirm'),
                        label: 'CLOSE SHIFT',
                        icon: Icons.lock_rounded,
                        color: AppColors.rose,
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        onPressed: _busy ? null : _submit,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(
    AppSurface surface,
    String label,
    String value, {
    bool strong = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: strong ? 13.5 : 12.5,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                color: strong ? surface.text : surface.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: strong ? 15 : 13,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: surface.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _variancePreview(AppSurface surface, double? variance) {
    if (variance == null) {
      return Text(
        'Enter the cash you counted to see the over / short amount.',
        style: TextStyle(fontSize: 11.5, color: surface.muted),
      );
    }
    if (variance.abs() <= 0.005) {
      return const Text(
        'Balanced',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: AppColors.success,
        ),
      );
    }
    if (variance > 0) {
      return Text(
        'Over ${peso(variance)}',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: AppColors.amber,
        ),
      );
    }
    return Text(
      'Short ${peso(-variance)}',
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: AppColors.danger,
      ),
    );
  }
}
