import '../../domain/staff/staff_models.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for staff and work logs (port of `StaffDao` / `StaffDaoAndroid`).
abstract class StaffDao {
  Future<List<Staff>> getAllStaff();
  Future<bool> updateStaff(Staff staff);
  Future<List<StaffWorkLog>> getWorkLogsForDate(String date);
  Future<List<StaffWorkLog>> getWorkLogsBetween(String start, String end);
  Future<void> addWorkLog(int staffId, String date, double hoursWorked);
  Future<void> removeWorkLog(int staffId, String date);
  Future<int> addStaff(
    String name,
    double dailySalary,
    double defaultHours, {
    String posRole,
    String pinHash,
  });
  Future<void> deleteStaff(int id);
}

class StaffDaoImpl implements StaffDao {
  StaffDaoImpl(this._database);

  final Database _database;

  static const _tStaff = DatabaseContents.tableStaff;
  static const _tLog = DatabaseContents.tableStaffWorkLog;

  @override
  Future<List<Staff>> getAllStaff() async {
    final rows = await _database.select('SELECT * FROM $_tStaff');
    final list = <Staff>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      if (id == null) continue;
      final role = asString(row['pos_role']);
      list.add(
        Staff(
          id,
          asString(row['name']) ?? '',
          asDouble(row['daily_salary']) ?? 0.0,
          asDouble(row['default_hours']) ?? 12.0,
          role == Staff.roleManager ? Staff.roleManager : Staff.roleCashier,
          asString(row['pin_hash']) ?? '',
        ),
      );
    }
    return list;
  }

  @override
  Future<bool> updateStaff(Staff staff) {
    return _database.update(_tStaff, {
      '_id': staff.id,
      'name': staff.name,
      'daily_salary': staff.dailySalary,
      'default_hours': staff.defaultHours,
      'pos_role': staff.posRole,
      'pin_hash': staff.pinHash,
    });
  }

  List<StaffWorkLog> _toLogs(List<Map<String, Object?>> rows) {
    final logs = <StaffWorkLog>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      final staffId = asInt(row['staff_id']);
      if (id == null || staffId == null) continue;
      logs.add(
        StaffWorkLog(
          id,
          staffId,
          asString(row['date']) ?? '',
          asDouble(row['hours_worked']) ?? 8.0,
        ),
      );
    }
    return logs;
  }

  @override
  Future<List<StaffWorkLog>> getWorkLogsForDate(String date) async {
    final rows = await _database.select(
      "SELECT * FROM $_tLog WHERE date = '$date'",
    );
    return _toLogs(rows);
  }

  @override
  Future<List<StaffWorkLog>> getWorkLogsBetween(
    String startDate,
    String endDate,
  ) async {
    final rows = await _database.select(
      "SELECT * FROM $_tLog WHERE date BETWEEN '$startDate' AND '$endDate'",
    );
    return _toLogs(rows);
  }

  @override
  Future<void> addWorkLog(int staffId, String date, double hoursWorked) async {
    await _database.insert(_tLog, {
      'staff_id': staffId,
      'date': date,
      'hours_worked': hoursWorked,
    });
  }

  @override
  Future<void> removeWorkLog(int staffId, String date) async {
    await _database.execute(
      'DELETE FROM $_tLog WHERE staff_id = $staffId AND date = \'$date\'',
    );
  }

  @override
  Future<int> addStaff(
    String name,
    double dailySalary,
    double defaultHours, {
    String posRole = Staff.roleCashier,
    String pinHash = '',
  }) {
    return _database.insert(_tStaff, {
      'name': name,
      'daily_salary': dailySalary,
      'default_hours': defaultHours,
      'pos_role': posRole,
      'pin_hash': pinHash,
    });
  }

  @override
  Future<void> deleteStaff(int id) async {
    await _database.delete(_tStaff, id);
    await _database.execute('DELETE FROM $_tLog WHERE staff_id = $id');
  }
}
