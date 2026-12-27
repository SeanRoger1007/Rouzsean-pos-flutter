class Staff {
  Staff(
    this.id,
    this.name,
    this.dailySalary, [
    this.defaultHours = 12.0,
    this.posRole = roleCashier,
    this.pinHash = '',
  ]);

  static const String roleCashier = 'CASHIER';
  static const String roleManager = 'MANAGER';

  final int id;
  String name;
  double dailySalary;
  double defaultHours;

  /// POS role: [roleCashier] or [roleManager]. Determines which PIN-protected
  /// actions this staff member may unlock.
  String posRole;

  /// SHA-256 hash of the 4-digit PIN, or '' when the staff has no PIN.
  String pinHash;

  bool get hasPin => pinHash.isNotEmpty;
  bool get isManager => posRole == roleManager;
  String get roleLabel => isManager ? 'Manager' : 'Cashier';
}

class StaffWorkLog {
  StaffWorkLog(this.id, this.staffId, this.date, this.hoursWorked);

  final int id;
  final int staffId;
  final String date;
  final double hoursWorked;
}
