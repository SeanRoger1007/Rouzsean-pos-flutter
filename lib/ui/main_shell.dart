import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/date_time_strategy.dart';
import '../core/formatters.dart';
import '../core/prefs.dart';
import '../domain/inventory/inventory.dart';
import '../domain/loading/loading_controller.dart';
import '../domain/shift/shift_controller.dart';
import '../domain/shift/shift_models.dart';
import '../domain/staff/staff_controller.dart';
import '../domain/staff/staff_models.dart';
import '../domain/theme_controller.dart';
import 'finance/finance_page.dart';
import 'home/store_overview_page.dart';
import 'inventory/inventory_page.dart';
import 'loading/loading_station_page.dart';
import 'owner/owner_consumption_page.dart';
import 'sale/report_page.dart';
import 'sale/sale_page.dart';
import 'settings/settings_page.dart';
import 'shift/shift_page.dart';
import 'staff/staff_page.dart';
import 'support/support_page.dart';
import 'theme.dart';
import 'utang/utang_page.dart';
import 'widgets/active_page_scope.dart';
import 'widgets/common.dart';
import 'widgets/dialogs.dart';
import 'widgets/pos_page_state.dart';

/// Main screen (port of `MainActivity`): gradient action bar, navigation
/// drawer and the ten pages of the original ViewPager.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with PosPageState {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;
  bool _startupDialogsShown = false;
  Shift? _openShift;

  static const int _shiftPageIndex = 11;

  static const List<String> _pageTitles = [
    'Store Overview',
    'Sale',
    'Inventory',
    'Receipt',
    'Finance',
    'Staff',
    'Rouzsean Use',
    'Settings',
    'Support',
    'Loading',
    'Utang',
    'Shift & Z-Reading',
  ];

  static const List<Widget> _pages = [
    StoreOverviewPage(),
    SalePage(),
    InventoryPage(),
    ReportPage(),
    FinancePage(),
    StaffPage(),
    OwnerConsumptionPage(),
    SettingsPage(),
    SupportPage(),
    LoadingStationPage(),
    UtangPage(),
    ShiftPage(),
  ];

  /// (page index, label, icon, icon tint) in drawer order.
  static const List<(int, String, IconData, Color?)> _drawerTopItems = [
    (0, 'Store Overview', Icons.dashboard_rounded, null),
    (1, 'Sale', Icons.shopping_cart_rounded, null),
    (2, 'Inventory', Icons.inventory_2_rounded, null),
    (9, 'Loading Station', Icons.smartphone_rounded, null),
    (3, 'Receipt', Icons.receipt_long_rounded, null),
    (10, 'Utang', Icons.handshake_rounded, Color(0xFFF59E0B)),
    (4, 'Finance', Icons.account_balance_rounded, null),
    (5, 'Staff', Icons.groups_rounded, null),
    (6, 'Rouzsean Use', Icons.person_rounded, Color(0xFFE91E63)),
  ];

  static const List<(int, String, IconData, Color?)> _drawerBottomItems = [
    (11, 'Shift & Z-Reading', Icons.point_of_sale_rounded, Color(0xFF10B981)),
    (7, 'Settings', Icons.settings_rounded, null),
    (8, 'Support', Icons.help_rounded, null),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupDialogs());
  }

  @override
  Future<void> reload() async {
    // The shell itself shows no data; pages listen to AppState on their own.
    // It only tracks whether a shift is open for the app bar chip.
    Shift? open;
    try {
      open = await ShiftController.instance.getOpenShift();
    } catch (_) {}
    if (mounted) {
      setState(() => _openShift = open);
    }
  }

  void _selectPage(int index) {
    setState(() => _currentIndex = index);
    _scaffoldKey.currentState?.closeDrawer();
  }

  Future<void> _showStartupDialogs() async {
    if (_startupDialogsShown) return;
    _startupDialogsShown = true;
    await _showClockInDialog();
    if (!mounted) return;
    await _checkLowStockAndAlert();
  }

  /// "Staff Attendance" prompt shown once per day when staff exist.
  Future<void> _showClockInDialog() async {
    final staffList = await StaffController.instance.getAllStaff();
    if (!mounted || staffList.isEmpty) return;

    final today = DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now());
    if (AppPrefs.instance.lastStaffPromptDate == today) return;

    final selectedStaffIds = <int>{};

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final surface = AppSurface.of(dialogContext);
          return Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: AppGradients.brand,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.how_to_reg_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Staff Attendance',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: surface.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Who is working today?',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: surface.muted),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final staff in staffList)
                          _StaffClockInTile(
                            staff: staff,
                            width: 100,
                            selected: selectedStaffIds.contains(staff.id),
                            onTap: () {
                              setDialogState(() {
                                if (!selectedStaffIds.remove(staff.id)) {
                                  selectedStaffIds.add(staff.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              foregroundColor: AppColors.red,
                              side: const BorderSide(color: AppColors.red),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(false),
                            child: const Text('NO ONE'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PosButton(
                            label: 'CONFIRM',
                            color: AppColors.green,
                            height: 48,
                            icon: Icons.check_rounded,
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    if (confirmed == true) {
      for (final id in selectedStaffIds) {
        await StaffController.instance.toggleWork(id, today, true);
      }
    }
    AppPrefs.instance.lastStaffPromptDate = today;
    if (confirmed == true && mounted) app.refreshAll();
  }

  /// Low stock alert: vibrates and lists products below their threshold and
  /// e-loading providers whose balance is below ₱100.
  Future<void> _checkLowStockAndAlert() async {
    try {
      final inventory = Inventory.instance;
      final products = await inventory.productCatalog.getAllProduct();
      final buffer = StringBuffer();
      var hasLowStock = false;

      for (final p in products) {
        final stock = await inventory.stock.getStockSumDoubleById(p.id);
        if (stock < p.lowStockThreshold) {
          hasLowStock = true;
          buffer.write('- ${p.name} (${formatQty(stock)} left)\n');
        }
      }

      try {
        final loadingCats = await LoadingController.instance.getAllCategories();
        for (final cat in loadingCats) {
          if (cat.balance < 100.0) {
            hasLowStock = true;
            buffer.write('- ${cat.name} Balance (${peso(cat.balance)})\n');
          }
        }
      } catch (_) {}

      if (hasLowStock && mounted) {
        unawaited(HapticFeedback.vibrate());
        await showMessageDialog(
          context,
          title: '⚠️ LOW STOCK ALERT',
          message: 'Please replenish the following items:\n\n$buffer',
        );
      }
    } catch (_) {}
  }

  Future<void> _openQuitDialog() async {
    final quit = await showConfirmDialog(
      context,
      title: 'Are you sure you want to QUIT?',
      positiveLabel: 'Quit',
      negativeLabel: 'No',
    );
    if (quit) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    final surface = AppSurface.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final scaffold = _scaffoldKey.currentState;
        if (scaffold != null && scaffold.isDrawerOpen) {
          scaffold.closeDrawer();
        } else {
          _openQuitDialog();
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        appBar: PosAppBar(
          title: _pageTitles[_currentIndex],
          onLeadingTap: () => _scaffoldKey.currentState?.openDrawer(),
          actions: [_shiftChip()],
        ),
        drawer: Drawer(
          backgroundColor: surface.card,
          child: _buildDrawer(isDark),
        ),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            for (var i = 0; i < _pages.length; i++)
              ActivePageScope(active: i == _currentIndex, child: _pages[i]),
          ],
        ),
      ),
    );
  }

  /// App bar pill showing whether a shift is open; tapping it opens the
  /// Shift & Z-Reading page.
  Widget _shiftChip() {
    final open = _openShift != null;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: Colors.white.withValues(alpha: open ? 0.26 : 0.14),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: const Key('appbar-shift-chip'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => _selectPage(_shiftPageIndex),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: open ? const Color(0xFF4ADE80) : Colors.white70,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  open ? 'SHIFT OPEN' : 'NO SHIFT',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawer(bool isDark) {
    final surface = AppSurface.of(context);
    final activeText = isDark ? const Color(0xFFC7D2FE) : AppColors.indigo;
    final inactiveText = surface.text;

    Widget sectionLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
      child: Text(
        text,
        style: TextStyle(
          color: surface.faint,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.3,
        ),
      ),
    );

    Widget item((int, String, IconData, Color?) entry) {
      final index = entry.$1;
      final isActive = index == _currentIndex;
      final iconColor = entry.$4 ?? (isActive ? activeText : surface.muted);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          color: isActive
              ? surface.tint(AppColors.indigo, 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _selectPage(index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive
                      ? AppColors.indigo.withValues(alpha: isDark ? 0.55 : 0.25)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: surface.tint(iconColor, 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(entry.$3, size: 19, color: iconColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      entry.$2,
                      style: TextStyle(
                        color: isActive ? activeText : inactiveText,
                        fontSize: 14.5,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (isActive)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: activeText,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: const BoxDecoration(gradient: AppGradients.brand),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const AppLogo(size: 46, radius: 13),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Rouzsean POS System',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Owner: Rouzsean',
                          style: TextStyle(
                            color: Color(0xFFFBCFE8),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Text(
                          'Store: Rouzsean Variety Store',
                          style: TextStyle(
                            color: Color(0xFFD1FAE5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sectionLabel('MENU'),
                for (final entry in _drawerTopItems) item(entry),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1, color: surface.border),
                ),
                sectionLabel('SYSTEM'),
                for (final entry in _drawerBottomItems) item(entry),
                const SizedBox(height: 8),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      'Rouzsean POS · v1.0.0',
                      style: TextStyle(color: surface.faint, fontSize: 10.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StaffClockInTile extends StatelessWidget {
  const _StaffClockInTile({
    required this.staff,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  final Staff staff;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final initial = staff.name.isEmpty
        ? '?'
        : staff.name.trim().substring(0, 1).toUpperCase();
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? surface.tint(AppColors.indigo, 0.1) : surface.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.indigo : surface.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: Stack(
                children: [
                  Center(
                    child: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: selected
                            ? AppGradients.brandSoft
                            : LinearGradient(
                                colors: [
                                  surface.muted.withValues(alpha: 0.35),
                                  surface.muted.withValues(alpha: 0.2),
                                ],
                              ),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 22,
                        color: AppColors.green,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              staff.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? surface.primary : surface.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
