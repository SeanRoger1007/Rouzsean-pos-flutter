/// A customer who can buy on utang (store credit).
class Customer {
  Customer(this.id, this.name, this.phone, {this.createdAt = ''});

  final int id;
  String name;
  String phone;
  final String createdAt;
}

/// A customer together with their current utang balance.
class CustomerAccount {
  CustomerAccount(this.customer, this.balance);

  final Customer customer;
  final double balance;

  bool get hasBalance => balance > 0.005;
}

/// One line of a customer's utang ledger: a charge made at checkout, a
/// payment that settles part (or all) of the balance, or a return that
/// reverses part of a charge after a void or refund.
class CustomerLedgerEntry {
  CustomerLedgerEntry(
    this.id,
    this.customerId,
    this.type,
    this.amount,
    this.date, {
    this.saleId = -1,
    this.account = '',
    this.note = '',
  });

  static const String typeCharge = 'CHARGE';
  static const String typePayment = 'PAYMENT';
  static const String typeReturn = 'RETURN';

  final int id;
  final int customerId;

  /// [typeCharge], [typePayment] or [typeReturn].
  final String type;

  /// Always positive; the direction is implied by [type].
  final double amount;

  /// SQL date-time string in Philippine time.
  final String date;

  /// The sale a charge or return belongs to, or -1 for payments.
  final int saleId;

  /// 'CASH' or 'GCASH' for payments, empty for charges and returns.
  final String account;

  final String note;

  bool get isCharge => type == typeCharge;
  bool get isPayment => type == typePayment;
  bool get isReturn => type == typeReturn;
}
