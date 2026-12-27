import '../../data/dao/staff_dao.dart';
import 'staff_models.dart';

/// Staff roster, attendance and salary computations (port of `StaffController`).
///
/// Salary for a work log is prorated: `dailySalary / defaultHours * hoursWorked`.
class StaffController {
  StaffController._(this._dao);

  static StaffController? _instance;

  final StaffDao _dao;

  static void init(StaffDao staffDao) {
    _instance = StaffController._(staffDao);
  }

  static StaffController get instance => _instance!;

  Future<List<Staff>> getAllStaff() => _dao.getAllStaff();

  Future<bool> updateStaff(Staff staff) => _dao.updateStaff(staff);

  Future<bool> hasWorkedToday(int staffId, String date) async {
    final logs = await _dao.getWorkLogsForDate(date);
    return logs.any((log) => log.staffId == staffId);
  }

  Future<List<StaffWorkLog>> getWorkLogsForDate(String date) =>
      _dao.getWorkLogsForDate(date);

  /// Marks the staff as working on [date] using their default hours, or
  /// removes the work log. Existing logs are left untouched when [worked].
  Future<void> toggleWork(int staffId, String date, bool worked) async {
    if (worked) {
      if (!await hasWorkedToday(staffId, date)) {
        var defaultHrs = 12.0;
        for (final s in await getAllStaff()) {
          if (s.id == staffId) {
            defaultHrs = s.defaultHours;
            break;
          }
        }
        await _dao.addWorkLog(staffId, date, defaultHrs);
      }
    } else {
      await _dao.removeWorkLog(staffId, date);
    }
  }

  /// Saves explicit hours for [staffId] on [date] (replaces an existing log).
  Future<void> setWorkHours(
    int staffId,
    String date,
    double hoursWorked,
  ) async {
    await _dao.removeWorkLog(staffId, date);
    await _dao.addWorkLog(staffId, date, hoursWorked);
  }

  Future<int> getStaffWorkedCount(String date) async =>
      (await _dao.getWorkLogsForDate(date)).length;

  Future<String> getStaffNamesWorkedOn(String date) async {
    final logs = await _dao.getWorkLogsForDate(date);
    if (logs.isEmpty) return 'None';

    final allStaff = await getAllStaff();
    final names = <String>[];
    for (final log in logs) {
      for (final s in allStaff) {
        if (s.id == log.staffId) {
          names.add(s.name);
          break;
        }
      }
    }
    return names.join(', ');
  }

  double _salaryFor(Staff staff, StaffWorkLog log) {
    final divisor = staff.defaultHours > 0 ? staff.defaultHours : 12.0;
    return (staff.dailySalary / divisor) * log.hoursWorked;
  }

  Future<double> getTotalSalaryForDate(String date) async {
    final logs = await _dao.getWorkLogsForDate(date);
    if (logs.isEmpty) return 0;
    final allStaff = await getAllStaff();
    var total = 0.0;
    for (final log in logs) {
      for (final s in allStaff) {
        if (s.id == log.staffId) {
          total += _salaryFor(s, log);
          break;
        }
      }
    }
    return total;
  }

  Future<double> getTotalSalaryBetween(String startDate, String endDate) async {
    final logs = await _dao.getWorkLogsBetween(startDate, endDate);
    if (logs.isEmpty) return 0;
    final allStaff = await getAllStaff();
    var total = 0.0;
    for (final log in logs) {
      for (final s in allStaff) {
        if (s.id == log.staffId) {
          total += _salaryFor(s, log);
          break;
        }
      }
    }
    return total;
  }

  Future<List<StaffWorkLog>> getWorkLogsBetween(String start, String end) =>
      _dao.getWorkLogsBetween(start, end);

  Future<int> addStaff(
    String name,
    double dailySalary,
    double defaultHours, {
    String posRole = Staff.roleCashier,
    String pinHash = '',
  }) => _dao.addStaff(
    name,
    dailySalary,
    defaultHours,
    posRole: posRole,
    pinHash: pinHash,
  );

  Future<void> deleteStaff(int id) => _dao.deleteStaff(id);
}
