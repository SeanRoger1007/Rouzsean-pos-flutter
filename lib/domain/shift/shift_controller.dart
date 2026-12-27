import 'dart:convert';

import '../../core/date_time_strategy.dart';
import '../../data/dao/shift_dao.dart';
import '../capital/capital_controller.dart';
import '../sale/sale_return.dart' show roundMoney;
import 'shift_models.dart';

/// Shifts and X / Z readings: open a shift with an opening float, read the
/// totals at any time (X-reading) and close it with a counted drawer
/// (Z-reading).
class ShiftController {
  ShiftController._(this._dao);

  static ShiftController? _instance;

  final ShiftDao _dao;

  static void init(ShiftDao dao) {
    _instance = ShiftController._(dao);
  }

  static ShiftController get instance => _instance!;

  Future<Shift?> getOpenShift() => _dao.getOpenShift();

  Future<List<Shift>> getClosedShifts() => _dao.getClosedShifts();

  /// Opens a shift for [openedBy] with [openingCash] in the drawer. Returns
  /// null when a shift is already open; throws [ArgumentError] for a negative
  /// or non-finite float.
  Future<Shift?> openShift({
    required String openedBy,
    required double openingCash,
  }) async {
    if (openingCash.isNaN || openingCash.isInfinite || openingCash < 0) {
      throw ArgumentError.value(openingCash, 'openingCash');
    }
    if (await _dao.getOpenShift() != null) return null;
    final capital = CapitalController.instance;
    final register = await capital.getStoreCash();
    final gcash = await capital.getGcashBalance();
    final now = DateTimeStrategy.getCurrentTime();
    final float = roundMoney(openingCash);
    final name = openedBy.trim().isEmpty ? 'Owner' : openedBy.trim();
    final id = await _dao.openShift(
      openedAt: now,
      openedBy: name,
      openingCash: float,
      registerAtOpen: register,
      gcashAtOpen: gcash,
    );
    return Shift(
      id: id,
      status: Shift.statusOpen,
      openedAt: now,
      openedBy: name,
      openingCash: float,
      registerAtOpen: register,
      gcashAtOpen: gcash,
    );
  }

  /// Current reading for [shift]: a live X-reading while the shift is open,
  /// or the frozen Z-reading saved when it was closed.
  Future<ShiftReading> readingFor(Shift shift, {String? asOf}) async {
    if (!shift.isOpen && shift.reportJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(shift.reportJson);
        if (decoded is Map) {
          return ShiftReading.fromJson(decoded.cast<String, Object?>());
        }
      } catch (_) {}
    }
    final capital = CapitalController.instance;
    final end = shift.closedAt ?? asOf ?? DateTimeStrategy.getCurrentTime();
    final totals = await _dao.collectTotals(start: shift.openedAt, end: end);
    var registerNow = await capital.getStoreCash();
    var gcashNow = await capital.getGcashBalance();
    if (!shift.isOpen) {
      // A closed shift without a saved report: rebuild the closing balances.
      final expected = shift.expectedCash;
      if (expected != null) {
        registerNow = roundMoney(
          shift.registerAtOpen + (expected - shift.openingCash),
        );
      }
      final gcashEnd = shift.gcashEnd;
      if (gcashEnd != null) gcashNow = gcashEnd;
    }
    return ShiftReading(
      shiftId: shift.id,
      isFinal: !shift.isOpen,
      openedAt: shift.openedAt,
      asOf: end,
      cashier: shift.openedBy,
      closedBy: shift.closedBy,
      openingCash: shift.openingCash,
      registerAtOpen: shift.registerAtOpen,
      registerNow: registerNow,
      gcashAtOpen: shift.gcashAtOpen,
      gcashNow: gcashNow,
      totals: totals,
      countedCash: shift.countedCash,
      notes: shift.notes,
    );
  }

  /// Closes [shift] with the counted drawer. The Z-reading is frozen into the
  /// shift row; when [updateRegister] is true and the drawer is over or
  /// short, the Cash Register is set to the counted cash.
  Future<ShiftCloseResult> closeShift({
    required Shift shift,
    required String closedBy,
    required double countedCash,
    String notes = '',
    bool updateRegister = true,
  }) async {
    if (!shift.isOpen) {
      return ShiftCloseResult.error('This shift is already closed.');
    }
    if (countedCash.isNaN || countedCash.isInfinite || countedCash < 0) {
      return ShiftCloseResult.error('Enter a valid counted cash amount.');
    }
    final now = DateTimeStrategy.getCurrentTime();
    final live = await readingFor(shift, asOf: now);
    final counted = roundMoney(countedCash);
    final frozen = live.frozen(
      counted: counted,
      closedBy: closedBy.trim().isEmpty ? 'Owner' : closedBy.trim(),
      notes: notes.trim(),
      closedAt: now,
    );
    await _dao.closeShift(
      id: shift.id,
      closedAt: now,
      closedBy: frozen.closedBy,
      countedCash: counted,
      expectedCash: frozen.expectedCash,
      variance: frozen.variance ?? 0.0,
      gcashEnd: frozen.gcashNow,
      totalSales: frozen.netSales,
      notes: frozen.notes,
      reportJson: jsonEncode(frozen.toJson()),
    );
    if (updateRegister && frozen.hasVariance) {
      await CapitalController.instance.setStoreCash(counted);
    }
    return ShiftCloseResult.success(frozen);
  }
}
