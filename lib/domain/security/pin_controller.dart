import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/prefs.dart';
import '../staff/staff_controller.dart';
import '../staff/staff_models.dart';

/// Who a PIN belongs to. The Owner is built in (owner PIN in preferences);
/// staff members are Cashier or Manager.
enum PinRole { cashier, manager, owner }

class PinHolder {
  const PinHolder({required this.name, required this.role, this.staffId});

  final String name;
  final PinRole role;
  final int? staffId;

  String get roleLabel => switch (role) {
    PinRole.owner => 'Owner',
    PinRole.manager => 'Manager',
    PinRole.cashier => 'Cashier',
  };
}

/// Actions that can be protected by a PIN, with the roles allowed to unlock
/// them.
enum PinAction {
  voidRefund('Void / Refund'),
  stockAdjust('Stock Adjustment'),
  restoreBackup('Restore Backup'),
  manageStaff('Staff & PIN settings'),
  ownerSettings('Owner PIN'),
  closeShift('Close Shift');

  const PinAction(this.label);

  final String label;

  /// True when [role] may unlock this action.
  bool allows(PinRole role) => switch (this) {
    PinAction.voidRefund ||
    PinAction.stockAdjust => role == PinRole.manager || role == PinRole.owner,
    PinAction.restoreBackup ||
    PinAction.manageStaff ||
    PinAction.ownerSettings => role == PinRole.owner,
    PinAction.closeShift => true,
  };

  /// Short description of the PIN needed, e.g. "Manager or Owner PIN".
  String get requirementLabel => switch (this) {
    PinAction.voidRefund || PinAction.stockAdjust => 'Manager or Owner PIN',
    PinAction.restoreBackup ||
    PinAction.manageStaff ||
    PinAction.ownerSettings => 'Owner PIN',
    PinAction.closeShift => 'staff PIN',
  };
}

/// Staff PIN hashes, the owner PIN and role checks.
///
/// A gate only asks for a PIN when some PIN exists that can unlock the action
/// ([canSatisfy]); with no PINs configured nothing is locked, so existing
/// stores are never shut out. PINs are stored as salted SHA-256 hashes.
class PinController {
  PinController._();

  static final PinController instance = PinController._();

  static const String _salt = 'rouzsean-pos-pin:';
  static final RegExp _fourDigits = RegExp(r'^\d{4}$');

  static bool isValidPin(String pin) => _fourDigits.hasMatch(pin);

  static String hashPin(String pin) =>
      sha256.convert(utf8.encode('$_salt$pin')).toString();

  bool get hasOwnerPin => AppPrefs.instance.ownerPinHash.isNotEmpty;

  Future<bool> get hasAnyPin async =>
      hasOwnerPin || (await _staffWithPin()).isNotEmpty;

  Future<List<Staff>> _staffWithPin() async {
    final staff = await StaffController.instance.getAllStaff();
    return staff.where((s) => s.pinHash.isNotEmpty).toList();
  }

  static PinRole _roleOf(Staff staff) =>
      staff.isManager ? PinRole.manager : PinRole.cashier;

  /// Whether any configured PIN is allowed to unlock [action].
  Future<bool> canSatisfy(PinAction action) async {
    if (hasOwnerPin && action.allows(PinRole.owner)) return true;
    for (final s in await _staffWithPin()) {
      if (action.allows(_roleOf(s))) return true;
    }
    return false;
  }

  /// Returns the staff member or owner whose PIN unlocks [action], or null
  /// when the PIN is wrong or belongs to a role that is not allowed.
  Future<PinHolder?> verify(String pin, PinAction action) async {
    if (!isValidPin(pin)) return null;
    final hash = hashPin(pin);
    if (hasOwnerPin &&
        hash == AppPrefs.instance.ownerPinHash &&
        action.allows(PinRole.owner)) {
      return const PinHolder(name: 'Owner', role: PinRole.owner);
    }
    for (final s in await _staffWithPin()) {
      if (s.pinHash == hash) {
        final role = _roleOf(s);
        if (action.allows(role)) {
          return PinHolder(name: s.name, role: role, staffId: s.id);
        }
      }
    }
    return null;
  }

  Future<void> setOwnerPin(String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must be 4 digits');
    }
    AppPrefs.instance.ownerPinHash = hashPin(pin);
  }

  Future<void> removeOwnerPin() async {
    AppPrefs.instance.ownerPinHash = '';
  }
}
