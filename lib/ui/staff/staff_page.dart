import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/date_time_strategy.dart';
import '../../core/formatters.dart';
import '../../domain/security/pin_controller.dart';
import '../../domain/staff/staff_controller.dart';
import '../../domain/staff/staff_models.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/pos_page_state.dart';

/// Port of `StaffFragment`: roster for a selectable date with attendance,
/// logged hours, earned salary and add / edit / log-hours / delete actions.
class StaffPage extends StatefulWidget {
  const StaffPage({super.key});

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> with PosPageState {
  DateTime _selectedDate = DateTimeStrategy.now();
  List<Staff> _staffList = [];
  Map<int, StaffWorkLog> _logsByStaff = {};

  static const List<Color> _avatarPalette = [
    AppColors.indigo,
    AppColors.violet,
    AppColors.cyan,
    AppColors.emerald,
    AppColors.amber,
    AppColors.pink,
    AppColors.rose,
  ];

  @override
  Future<void> reload() async {
    final token = beginLoad();
    try {
      final dateStr = DateTimeStrategy.getSQLDateFormat(_selectedDate);
      final controller = StaffController.instance;
      final staffList = await controller.getAllStaff();
      final logs = await controller.getWorkLogsForDate(dateStr);
      final logMap = <int, StaffWorkLog>{
        for (final log in logs) log.staffId: log,
      };
      if (!isCurrent(token)) return;
      setState(() {
        _staffList = staffList;
        _logsByStaff = logMap;
      });
    } catch (e) {
      debugPrint('StaffPage reload failed: $e');
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
      ),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(
      () => _selectedDate = DateTimeStrategy.calendarDate(
        picked.year,
        picked.month,
        picked.day,
      ),
    );
    reload();
  }

  void _shiftDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
    reload();
  }

  Future<void> _toggleWork(Staff staff, bool working) async {
    final dateStr = DateTimeStrategy.getSQLDateFormat(_selectedDate);
    await StaffController.instance.toggleWork(staff.id, dateStr, working);
    if (mounted) app.refreshAll();
  }

  Future<void> _showAddStaffDialog() async {
    if (!await requirePin(context, PinAction.manageStaff)) return;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => const _StaffFormDialog(staff: null),
    );
  }

  Future<void> _showEditDialog(Staff staff) async {
    if (!await requirePin(context, PinAction.manageStaff)) return;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _StaffFormDialog(staff: staff),
    );
  }

  void _showHoursDialog(Staff staff) {
    final dateStr = DateTimeStrategy.getSQLDateFormat(_selectedDate);
    final existing = _logsByStaff[staff.id];
    showDialog<void>(
      context: context,
      builder: (_) => _LogHoursDialog(
        staff: staff,
        dateStr: dateStr,
        existingHours: existing?.hoursWorked,
      ),
    );
  }

  Future<void> _confirmDelete(Staff staff) async {
    if (!await requirePin(context, PinAction.manageStaff)) return;
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Staff',
      message:
          'Are you sure you want to delete ${staff.name}? All their work logs will also be removed.',
      positiveLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await StaffController.instance.deleteStaff(staff.id);
    if (mounted) app.refreshAll();
  }

  Color _fg(AppSurface surface, Color color) {
    if (!surface.isDark) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness(math.max(0.62, math.min(0.78, hsl.lightness)))
        .toColor();
  }

  double _earned(Staff staff, StaffWorkLog? log) {
    final divisor = staff.defaultHours > 0 ? staff.defaultHours : 12.0;
    return (staff.dailySalary / divisor) * (log?.hoursWorked ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final dateStr = DateTimeStrategy.getSQLDateFormat(_selectedDate);

    var onDuty = 0;
    var payroll = 0.0;
    for (final staff in _staffList) {
      final log = _logsByStaff[staff.id];
      if (log != null) {
        onDuty++;
        payroll += _earned(staff, log);
      }
    }

    return Material(
      color: surface.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _navButton(
                      surface,
                      Icons.chevron_left_rounded,
                      () => _shiftDate(-1),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _pickDate,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: surface.card,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: surface.border),
                            boxShadow: surface.shadow,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.calendar_today_rounded,
                                size: 14,
                                color: AppColors.indigo,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    dateStr,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: surface.text,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _navButton(
                      surface,
                      Icons.chevron_right_rounded,
                      () => _shiftDate(1),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _summaryCard(
                        surface,
                        icon: Icons.groups_rounded,
                        color: AppColors.emerald,
                        label: 'ON DUTY',
                        value: '$onDuty/${_staffList.length}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryCard(
                        surface,
                        icon: Icons.payments_rounded,
                        color: AppColors.amber,
                        label: 'PAYROLL (DAY)',
                        value: peso(payroll),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                PosButton(
                  label: 'ADD NEW STAFF',
                  icon: Icons.person_add_alt_1_rounded,
                  color: AppColors.indigo,
                  height: 50,
                  width: double.infinity,
                  onPressed: _showAddStaffDialog,
                  textStyle: const TextStyle(fontSize: 14.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _staffList.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.group_off_rounded,
                            size: 52,
                            color: surface.faint,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No staff yet',
                            style: TextStyle(
                              color: surface.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap "ADD NEW STAFF" to register employees.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: surface.muted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    itemCount: _staffList.length,
                    itemBuilder: (context, index) {
                      final staff = _staffList[index];
                      return _staffCard(surface, staff, _logsByStaff[staff.id]);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _navButton(AppSurface surface, IconData icon, VoidCallback onTap) {
    return Material(
      color: surface.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: surface.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: surface.text, size: 22),
        ),
      ),
    );
  }

  Widget _summaryCard(
    AppSurface surface, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
      ),
      child: Row(
        children: [
          IconBadge(
            icon: icon,
            color: color,
            size: 36,
            radius: 11,
            gradient: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: surface.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: surface.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _staffCard(AppSurface surface, Staff staff, StaffWorkLog? log) {
    final worked = log != null;
    final earned = _earned(staff, log);
    final name = staff.name;
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
    final colorIndex =
        name.codeUnits.fold<int>(0, (sum, code) => sum + code) %
        _avatarPalette.length;
    final avatarColor = _avatarPalette[colorIndex];

    return SoftCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      radius: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: AppGradients.forColor(avatarColor),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: avatarColor.withValues(alpha: 0.32),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: surface.text,
                        ),
                      ),
                    ),
                    if (worked)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: PillChip(
                          label: 'ON DUTY',
                          color: AppColors.success,
                          fontSize: 9,
                        ),
                      ),
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Checkbox(
                        value: worked,
                        onChanged: (value) =>
                            _toggleWork(staff, value ?? false),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${peso(staff.dailySalary)} / ${staff.defaultHours.toStringAsFixed(1)}h',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: surface.muted,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    PillChip(
                      label: staff.roleLabel.toUpperCase(),
                      icon: staff.isManager
                          ? Icons.shield_rounded
                          : Icons.person_rounded,
                      color: staff.isManager
                          ? AppColors.violet
                          : AppColors.slate500,
                      fontSize: 9,
                    ),
                    if (staff.hasPin)
                      const PillChip(
                        label: 'PIN SET',
                        icon: Icons.lock_rounded,
                        color: AppColors.success,
                        fontSize: 9,
                      ),
                  ],
                ),
                if (worked) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Worked: ${log.hoursWorked.toStringAsFixed(1)} hrs (Earned: ${peso(earned)})',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: surface.isDark
                          ? const Color(0xFF6EE7B7)
                          : AppColors.success,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    _pillButton(
                      surface,
                      label: 'Edit',
                      icon: Icons.edit_rounded,
                      color: AppColors.indigo,
                      onTap: () => _showEditDialog(staff),
                    ),
                    const SizedBox(width: 6),
                    _pillButton(
                      surface,
                      label: 'Log',
                      icon: Icons.schedule_rounded,
                      color: AppColors.success,
                      onTap: () => _showHoursDialog(staff),
                    ),
                    const SizedBox(width: 6),
                    _pillButton(
                      surface,
                      label: 'X',
                      icon: Icons.close_rounded,
                      color: AppColors.danger,
                      onTap: () => _confirmDelete(staff),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillButton(
    AppSurface surface, {
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final fg = _fg(surface, color);
    return Material(
      color: surface.tint(color, 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Register New Staff" / "Edit Staff" dialog.
class _StaffFormDialog extends StatefulWidget {
  const _StaffFormDialog({required this.staff});

  final Staff? staff;

  @override
  State<_StaffFormDialog> createState() => _StaffFormDialogState();
}

class _StaffFormDialogState extends State<_StaffFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _salaryController;
  late final TextEditingController _hoursController;
  late final TextEditingController _pinController;
  String _role = Staff.roleCashier;
  bool _removePin = false;
  bool _busy = false;

  bool get _isEdit => widget.staff != null;

  @override
  void initState() {
    super.initState();
    final staff = widget.staff;
    _nameController = TextEditingController(text: staff?.name ?? '');
    _salaryController = TextEditingController(
      text: staff == null ? '300' : staff.dailySalary.toString(),
    );
    _hoursController = TextEditingController(
      text: staff == null ? '12.0' : staff.defaultHours.toString(),
    );
    _pinController = TextEditingController();
    _role = staff?.posRole ?? Staff.roleCashier;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _salaryController.dispose();
    _hoursController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    final salaryStr = _salaryController.text.trim();
    final hoursStr = _hoursController.text.trim();
    if (name.isEmpty || salaryStr.isEmpty || hoursStr.isEmpty) {
      showToast(context, 'Please fill all fields');
      return;
    }
    final salary = double.tryParse(salaryStr);
    final hours = double.tryParse(hoursStr);
    if (salary == null || hours == null || salary < 0 || hours <= 0) {
      showToast(context, 'Please fill all fields');
      return;
    }
    final pin = _pinController.text.trim();
    if (!_removePin && pin.isNotEmpty && !PinController.isValidPin(pin)) {
      showToast(context, 'PIN must be 4 digits');
      return;
    }
    final staff = widget.staff;
    final String pinHash;
    if (_removePin) {
      pinHash = '';
    } else if (pin.isNotEmpty) {
      pinHash = PinController.hashPin(pin);
    } else {
      pinHash = staff?.pinHash ?? '';
    }
    setState(() => _busy = true);
    try {
      final controller = StaffController.instance;
      if (staff == null) {
        await controller.addStaff(
          name,
          salary,
          hours,
          posRole: _role,
          pinHash: pinHash,
        );
      } else {
        staff.name = name;
        staff.dailySalary = salary;
        staff.defaultHours = hours;
        staff.posRole = _role;
        staff.pinHash = pinHash;
        await controller.updateStaff(staff);
      }
      if (!mounted) return;
      context.read<AppState>().refreshAll();
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(AppSurface surface, String text) {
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

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final title = _isEdit
        ? 'Edit Staff: ${widget.staff!.name}'
        : 'Register New Staff';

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
                  IconBadge(
                    icon: _isEdit
                        ? Icons.edit_rounded
                        : Icons.person_add_alt_1_rounded,
                    color: _isEdit ? AppColors.violet : AppColors.indigo,
                    size: 46,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
              _label(surface, 'Staff Name:'),
              TextField(
                controller: _nameController,
                autofocus: !_isEdit,
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'Name',
                  icon: Icons.person_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Daily Salary (₱):'),
              TextField(
                controller: _salaryController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'Salary',
                  icon: Icons.payments_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Baseline Work Hours:'),
              TextField(
                controller: _hoursController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: _isEdit ? 'Default Hours' : 'Default Hours (e.g. 12)',
                  icon: Icons.schedule_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'POS Role:'),
              PosSegmented<String>(
                height: 42,
                items: const [
                  PosSegment(
                    Staff.roleCashier,
                    'Cashier',
                    icon: Icons.person_rounded,
                  ),
                  PosSegment(
                    Staff.roleManager,
                    'Manager',
                    icon: Icons.shield_rounded,
                  ),
                ],
                value: _role,
                color: AppColors.indigo,
                onChanged: (value) => setState(() => _role = value),
              ),
              const SizedBox(height: 6),
              Text(
                'Managers unlock Void / Refund and Stock Adjustment with their PIN.',
                style: TextStyle(fontSize: 11.5, color: surface.muted),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _label(
                      surface,
                      _isEdit && widget.staff!.hasPin
                          ? 'PIN (4 digits, blank keeps current):'
                          : 'PIN (optional, 4 digits):',
                    ),
                  ),
                  if (_isEdit && widget.staff!.hasPin)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _removePin = !_removePin;
                          _pinController.clear();
                        }),
                        child: Text(
                          _removePin ? 'Keep PIN' : 'Remove PIN',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.danger,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              TextField(
                key: const Key('staff-pin-field'),
                controller: _pinController,
                enabled: !_removePin,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface
                    .inputDecoration(
                      hint: _removePin ? 'PIN will be removed' : 'e.g. 1234',
                      icon: Icons.lock_rounded,
                    )
                    .copyWith(counterText: ''),
                onSubmitted: (_) => _submit(),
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
                        minimumSize: const Size(0, 48),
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
                    child: PosButton(
                      label: _isEdit ? 'SAVE' : 'Register',
                      icon: Icons.check_rounded,
                      color: _isEdit ? AppColors.success : AppColors.indigo,
                      height: 48,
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

/// "Log Hours for: NAME" dialog.
class _LogHoursDialog extends StatefulWidget {
  const _LogHoursDialog({
    required this.staff,
    required this.dateStr,
    this.existingHours,
  });

  final Staff staff;
  final String dateStr;
  final double? existingHours;

  @override
  State<_LogHoursDialog> createState() => _LogHoursDialogState();
}

class _LogHoursDialogState extends State<_LogHoursDialog> {
  late final TextEditingController _hoursController;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.existingHours ?? widget.staff.defaultHours;
    _hoursController = TextEditingController(text: initial.toString());
  }

  @override
  void dispose() {
    _hoursController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final hours = double.tryParse(_hoursController.text.trim());
    if (hours == null || hours.isNaN || hours.isInfinite || hours <= 0) {
      showToast(context, 'Invalid input');
      return;
    }
    setState(() => _busy = true);
    await StaffController.instance.setWorkHours(
      widget.staff.id,
      widget.dateStr,
      hours,
    );
    if (!mounted) return;
    context.read<AppState>().refreshAll();
    Navigator.of(context).pop();
  }

  Future<void> _removeLog() async {
    if (_busy) return;
    setState(() => _busy = true);
    await StaffController.instance.toggleWork(
      widget.staff.id,
      widget.dateStr,
      false,
    );
    if (!mounted) return;
    context.read<AppState>().refreshAll();
    Navigator.of(context).pop();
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.schedule_rounded,
                    color: AppColors.amber,
                    size: 46,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Log Hours for: ${widget.staff.name}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.dateStr,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Hours Worked Today:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: surface.muted,
                  ),
                ),
              ),
              TextField(
                controller: _hoursController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(
                  color: surface.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
                decoration: surface.inputDecoration(
                  hint: 'Hours',
                  icon: Icons.timer_rounded,
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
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
                    child: PosButton(
                      label: 'Save',
                      icon: Icons.check_rounded,
                      color: AppColors.success,
                      height: 48,
                      onPressed: _busy ? null : _save,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : _removeLog,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Remove Work Log'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.4),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
