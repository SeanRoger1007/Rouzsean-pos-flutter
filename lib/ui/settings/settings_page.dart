import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/bootstrap.dart';
import '../../core/date_time_strategy.dart';
import '../../core/prefs.dart';
import '../../data/sync_controller.dart';
import '../../domain/backup_bundle.dart';
import '../../domain/backup_controller.dart';
import '../../domain/backup_validator.dart';
import '../../domain/inventory_settings_controller.dart';
import '../../domain/security/pin_controller.dart';
import '../../domain/theme_controller.dart';
import '../../services/printer_service.dart';
import '../security/pin_dialog.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import 'printer_page.dart';

/// Port of `SettingsFragment`: Printers shortcut, General (threshold, date
/// format, theme), Receipt, Multi-Device Sync and Database & Sync sections.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _thresholdController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _serverIpController = TextEditingController();

  bool _hidePhone = false;
  int _dateFormatIndex = 0;
  int _syncModeIndex = 0;
  String _localIp = '0.0.0.0';
  bool _generalOpen = false;
  bool _receiptOpen = false;
  bool _syncOpen = false;
  bool _pinOpen = false;
  bool _ownerPinSet = false;
  bool _databaseOpen = false;
  bool _busy = false;

  static const List<String> _syncModes = [
    'OFF',
    'Main Terminal (Server)',
    'Secondary Terminal (Client)',
  ];
  static const List<String> _formats = DateTimeStrategy.selectableFormats;

  @override
  void initState() {
    super.initState();
    _loadPrefsIntoFields();
    final sync = SyncController.instance;
    _syncModeIndex = sync.mode.index;
    _serverIpController.text = sync.serverIp;
    if (sync.mode == SyncMode.main) _loadLocalIp();
  }

  void _loadPrefsIntoFields() {
    final prefs = AppPrefs.instance;
    _ownerPinSet = PinController.instance.hasOwnerPin;
    _addressController.text = prefs.receiptAddress;
    _phoneController.text = prefs.receiptPhone;
    _hidePhone = prefs.receiptHidePhone;
    _thresholdController.text = InventorySettingsController.instance
        .getLowStockThreshold()
        .toString();
    final formatIndex = _formats.indexOf(prefs.dateFormat);
    _dateFormatIndex = formatIndex < 0 ? 0 : formatIndex;
  }

  @override
  void dispose() {
    _thresholdController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _serverIpController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalIp() async {
    try {
      final ip = await SyncController.instance.getLocalIpAddress();
      if (mounted) setState(() => _localIp = ip);
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_busy) return;
    final prefs = AppPrefs.instance;
    prefs.receiptAddress = _addressController.text;
    prefs.receiptPhone = _phoneController.text;
    prefs.receiptHidePhone = _hidePhone;

    final thresholdValue = _thresholdController.text.trim();
    if (thresholdValue.isNotEmpty) {
      final newThreshold = int.tryParse(thresholdValue);
      if (newThreshold != null) {
        final safeThreshold = newThreshold < 0 ? 0 : newThreshold;
        InventorySettingsController.instance.setLowStockThreshold(
          safeThreshold,
        );
        _thresholdController.text = safeThreshold.toString();
      }
    }

    final newDateFormat = _formats[_dateFormatIndex];
    prefs.dateFormat = newDateFormat;
    DateTimeStrategy.setCustomFormat(newDateFormat);

    final sync = SyncController.instance;
    final oldMode = sync.mode;
    final oldIp = sync.serverIp;
    final newMode = SyncMode.values[_syncModeIndex];
    final newIp = _serverIpController.text.trim();
    sync.setMode(newMode);
    sync.setServerIp(newIp);

    if (newMode != oldMode || newIp != oldIp) {
      showToast(context, 'Sync settings updated. Restarting...');
      await sync.restart();
    } else {
      showToast(context, 'Success');
    }
  }

  Future<void> _exportDatabase() async {
    if (_busy) return;
    if (!AppBootstrap.database.supportsFileBackup) {
      showToast(
        context,
        'Backup is not available on the web build.',
        long: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await AppBootstrap.database.readFileBytes();
      if (!mounted) return;
      if (bytes == null) {
        showToast(context, 'Failed to save backup');
        return;
      }
      // One file with the database plus the settings that should move with
      // it (theme, receipt header, date format, default low-stock threshold).
      final bundle = BackupBundle.buildZip(
        dbBytes: bytes,
        settings: AppPrefs.instance.exportTransferableSettings(),
      );
      final stamp = DateTimeStrategy.formatDate(
        DateTimeStrategy.now(),
        'yyyy-MM-dd_HHmm',
      );
      final result = await BackupController.exportDatabase(
        bundle,
        'POS_Backup_$stamp.zip',
      );
      if (!mounted) return;
      if (result == null) return; // cancelled
      showToast(
        context,
        result ? 'Backup saved successfully!' : 'Failed to save backup',
      );
    } catch (_) {
      if (mounted) showToast(context, 'Failed to save backup');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setOwnerPin() async {
    final pin = await showSetPinDialog(context);
    if (pin == null || !mounted) return;
    await PinController.instance.setOwnerPin(pin);
    if (!mounted) return;
    setState(() => _ownerPinSet = true);
    showToast(context, 'Owner PIN saved');
  }

  Future<void> _changeOwnerPin() async {
    if (!await requirePin(context, PinAction.ownerSettings)) return;
    if (!mounted) return;
    final pin = await showSetPinDialog(context, title: 'Change Owner PIN');
    if (pin == null || !mounted) return;
    await PinController.instance.setOwnerPin(pin);
    if (!mounted) return;
    showToast(context, 'Owner PIN updated');
  }

  Future<void> _removeOwnerPin() async {
    if (!await requirePin(context, PinAction.ownerSettings)) return;
    if (!mounted) return;
    await PinController.instance.removeOwnerPin();
    if (!mounted) return;
    setState(() => _ownerPinSet = false);
    showToast(context, 'Owner PIN removed');
  }

  Future<void> _importDatabase() async {
    if (_busy) return;
    if (!AppBootstrap.database.supportsFileBackup) {
      showToast(
        context,
        'Backup is not available on the web build.',
        long: true,
      );
      return;
    }
    if (!await requirePin(context, PinAction.restoreBackup)) return;
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Restore Data',
      message:
          'This will DELETE all current data on this device and replace it with the backup. Proceed?\n\n'
          'A safety copy of the current data is saved first.',
      positiveLabel: 'Yes, Restore',
    );
    if (!confirmed || !mounted) return;
    final picked = await BackupController.pickBackupFile();
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final contents = BackupBundle.parse(picked);
      if (contents == null) {
        if (!mounted) return;
        setState(() => _busy = false);
        await showMessageDialog(
          context,
          title: 'Invalid Backup',
          message: 'That file is not a Rouzsean POS backup.',
          buttonLabel: 'Close',
        );
        return;
      }
      final problem = await validateBackupBytes(contents.dbBytes);
      if (problem != null) {
        if (!mounted) return;
        setState(() => _busy = false);
        await showMessageDialog(
          context,
          title: 'Cannot Restore',
          message: problem,
          buttonLabel: 'Close',
        );
        return;
      }
      final ok = await AppBootstrap.database.overwriteWithBytes(
        contents.dbBytes,
      );
      if (!mounted) return;
      if (!ok) {
        showToast(context, 'Failed to restore backup');
        return;
      }
      final settings = contents.settings;
      if (settings != null) {
        await AppPrefs.instance.applyTransferableSettings(settings);
        DateTimeStrategy.setCustomFormat(AppPrefs.instance.dateFormat);
        if (!mounted) return;
        context.read<ThemeController>().setTheme(AppPrefs.instance.theme);
      }
      if (!mounted) return;
      _loadPrefsIntoFields();
      showToast(context, 'Restore successful! Restarting...');
      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted) {
        setState(() {});
        context.read<AppState>().refreshAll();
      }
    } catch (_) {
      if (mounted) showToast(context, 'Failed to restore backup');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _fieldLabel(AppSurface surface, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: surface.muted,
        ),
      ),
    );
  }

  Widget _styledDropdown(
    AppSurface surface, {
    required int value,
    required List<String> items,
    required ValueChanged<int?> onChanged,
  }) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surface.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surface.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          value: value,
          dropdownColor: surface.card,
          style: TextStyle(
            color: surface.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          iconEnabledColor: surface.muted,
          items: [
            for (var i = 0; i < items.length; i++)
              DropdownMenuItem<int>(value: i, child: Text(items[i])),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _navRow(
    AppSurface surface, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final radius = BorderRadius.circular(18);
    return Container(
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: radius,
        border: Border.all(color: surface.border),
        boxShadow: surface.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                IconBadge(
                  icon: icon,
                  color: color,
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
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: surface.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 12, color: surface.muted),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: surface.faint,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _expandableSection(
    AppSurface surface, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool open,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    final radius = BorderRadius.circular(18);
    return Container(
      decoration: BoxDecoration(
        color: surface.card,
        borderRadius: radius,
        border: Border.all(
          color: open ? color.withValues(alpha: 0.45) : surface.border,
        ),
        boxShadow: surface.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    IconBadge(
                      icon: icon,
                      color: color,
                      size: 40,
                      radius: 12,
                      gradient: open,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: surface.text,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: surface.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: surface.muted,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(height: 1, color: surface.border),
                  const SizedBox(height: 14),
                  child,
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    final isDark = themeController.isDark;
    final surface = AppSurface.of(context);

    return Material(
      color: surface.bg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---- Printers ----
            _navRow(
              surface,
              icon: Icons.print_rounded,
              color: AppColors.indigo,
              title: 'Printers',
              subtitle: BluetoothPrinterService.instance.isSupported
                  ? 'Bluetooth thermal printer setup'
                  : 'System print dialog & receipt paper size',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PrinterPage()),
                );
              },
            ),
            const SizedBox(height: 10),
            // ---- General ----
            _expandableSection(
              surface,
              icon: Icons.tune_rounded,
              color: AppColors.violet,
              title: 'General',
              subtitle: 'Low stock threshold, date format & theme',
              open: _generalOpen,
              onToggle: () => setState(() => _generalOpen = !_generalOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel(surface, 'Default Low Stock Threshold'),
                  TextField(
                    controller: _thresholdController,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: surface.text, fontSize: 14),
                    decoration: surface.inputDecoration(
                      hint: 'e.g. 10',
                      icon: Icons.notifications_active_rounded,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel(surface, 'Date Format'),
                  _styledDropdown(
                    surface,
                    value: _dateFormatIndex,
                    items: _formats,
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _dateFormatIndex = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel(surface, 'Theme'),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: surface.field,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: surface.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isDark ? 'Dark mode' : 'Light mode',
                                style: TextStyle(
                                  color: surface.text,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Tap the switch to change appearance',
                                style: TextStyle(
                                  color: surface.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _ThemeToggle(
                          isDark: isDark,
                          onTap: () => context.read<ThemeController>().toggle(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // ---- Receipt ----
            _expandableSection(
              surface,
              icon: Icons.receipt_long_rounded,
              color: AppColors.amber,
              title: 'Receipt',
              subtitle: 'Store address, phone & print options',
              open: _receiptOpen,
              onToggle: () => setState(() => _receiptOpen = !_receiptOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel(surface, 'Store Address'),
                  TextField(
                    controller: _addressController,
                    style: TextStyle(color: surface.text, fontSize: 14),
                    decoration: surface.inputDecoration(
                      hint: 'Address',
                      icon: Icons.location_on_rounded,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel(surface, 'Phone Number'),
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    style: TextStyle(color: surface.text, fontSize: 14),
                    decoration: surface.inputDecoration(
                      hint: 'Phone',
                      icon: Icons.phone_rounded,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: surface.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: surface.border),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 36,
                          height: 40,
                          child: Checkbox(
                            value: _hidePhone,
                            onChanged: (value) =>
                                setState(() => _hidePhone = value ?? false),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                setState(() => _hidePhone = !_hidePhone),
                            child: Text(
                              'Hide Phone in Receipt',
                              style: TextStyle(
                                color: surface.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // ---- Multi-Device Sync ----
            _expandableSection(
              surface,
              icon: Icons.sync_rounded,
              color: AppColors.cyan,
              title: 'Multi-Device Sync',
              subtitle: 'Terminal role & server address',
              open: _syncOpen,
              onToggle: () => setState(() => _syncOpen = !_syncOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel(surface, 'Device Role'),
                  _styledDropdown(
                    surface,
                    value: _syncModeIndex,
                    items: _syncModes,
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _syncModeIndex = value);
                      if (value == 1) _loadLocalIp();
                    },
                  ),
                  if (_syncModeIndex == 1) ...[
                    const SizedBox(height: 14),
                    _fieldLabel(
                      surface,
                      'Main Terminal IP (Give this to other devices)',
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: surface.tint(AppColors.cyan, 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.cyan.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lan_rounded,
                            size: 20,
                            color: AppColors.cyan,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _localIp,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: surface.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_syncModeIndex == 2) ...[
                    const SizedBox(height: 14),
                    _fieldLabel(surface, 'Main Terminal IP Address'),
                    TextField(
                      controller: _serverIpController,
                      style: TextStyle(color: surface.text, fontSize: 14),
                      decoration: surface.inputDecoration(
                        hint: 'e.g. 192.168.1.5',
                        icon: Icons.lan_rounded,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            // ---- PIN & Roles ----
            _expandableSection(
              surface,
              icon: Icons.lock_rounded,
              color: AppColors.rose,
              title: 'PIN & Roles',
              subtitle: _ownerPinSet ? 'Owner PIN is set' : 'No Owner PIN yet',
              open: _pinOpen,
              onToggle: () => setState(() => _pinOpen = !_pinOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'With an Owner PIN:\n'
                    '• Void / Refund and Stock Adjustment ask for a Manager or '
                    'Owner PIN.\n'
                    '• Restoring a backup and changing staff ask for the '
                    'Owner PIN.\n'
                    '• Closing a shift asks for any staff PIN.\n'
                    'Cashier and Manager PINs are set per staff member in the '
                    'Staff page.',
                    style: TextStyle(
                      fontSize: 12,
                      color: surface.muted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        _ownerPinSet
                            ? Icons.verified_user_rounded
                            : Icons.gpp_maybe_rounded,
                        size: 18,
                        color: _ownerPinSet
                            ? AppColors.success
                            : AppColors.amber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _ownerPinSet
                              ? 'Owner PIN is set'
                              : 'No Owner PIN yet',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (!_ownerPinSet)
                    PosButton(
                      label: 'SET OWNER PIN',
                      icon: Icons.lock_rounded,
                      color: AppColors.indigo,
                      height: 46,
                      onPressed: _setOwnerPin,
                      textStyle: const TextStyle(fontSize: 13.5),
                    )
                  else ...[
                    PosButton(
                      label: 'CHANGE OWNER PIN',
                      icon: Icons.password_rounded,
                      color: AppColors.indigo,
                      height: 46,
                      onPressed: _changeOwnerPin,
                      textStyle: const TextStyle(fontSize: 13.5),
                    ),
                    const SizedBox(height: 8),
                    PosButton(
                      label: 'REMOVE OWNER PIN',
                      icon: Icons.lock_open_rounded,
                      color: AppColors.danger,
                      height: 46,
                      onPressed: _removeOwnerPin,
                      textStyle: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            // ---- Database & Sync ----
            _expandableSection(
              surface,
              icon: Icons.backup_rounded,
              color: AppColors.emerald,
              title: 'Database & Sync',
              subtitle: 'Backup and restore your data',
              open: _databaseOpen,
              onToggle: () => setState(() => _databaseOpen = !_databaseOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PosButton(
                    label: 'EXPORT/BACKUP DATA',
                    icon: Icons.file_upload_rounded,
                    color: AppColors.cyan,
                    height: 48,
                    onPressed: _busy ? null : _exportDatabase,
                    textStyle: const TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saves one backup file with your products, sales, stock, '
                    'money, utang and app settings. Copy it to a new device '
                    'and restore it there.',
                    style: TextStyle(fontSize: 11.5, color: surface.muted),
                  ),
                  const SizedBox(height: 14),
                  PosButton(
                    label: 'IMPORT/RESTORE DATA',
                    icon: Icons.settings_backup_restore_rounded,
                    color: AppColors.amber,
                    height: 48,
                    onPressed: _busy ? null : _importDatabase,
                    textStyle: const TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Warning: This will overwrite ALL existing data on this device.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'The backup file is checked before restoring, and a safety '
                    'copy of your current data is kept in the backups folder. '
                    'A daily safety copy is saved automatically.',
                    style: TextStyle(fontSize: 11.5, color: surface.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            PosButton(
              label: 'SAVE',
              icon: Icons.save_rounded,
              color: AppColors.success,
              height: 54,
              width: double.infinity,
              onPressed: _busy ? null : _save,
              textStyle: const TextStyle(fontSize: 16, letterSpacing: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated light / dark switch.
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        width: 72,
        height: 38,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          gradient: isDark ? AppGradients.brandSoft : AppGradients.amber,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: (isDark ? AppColors.violet : AppColors.amber).withValues(
                alpha: 0.3,
              ),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: isDark
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(
                isDark ? Icons.nightlight_round : Icons.wb_sunny_rounded,
                size: 17,
                color: isDark ? AppColors.violet : AppColors.amber,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
