import '../../core/date_time_strategy.dart';
import '../../data/dao/customer_dao.dart';
import '../capital/capital_controller.dart';
import 'customer.dart';

/// Customer utang (credit) accounts: charges made at checkout and the
/// payments that settle them.
///
/// A payment adds to the Cash Register / GCash balance, but it is not new
/// income: the sale was already counted as revenue when it was charged to
/// the customer.
class CustomerController {
  CustomerController._(this._dao);

  static CustomerController? _instance;

  final CustomerDao _dao;

  static void init(CustomerDao customerDao) {
    _instance = CustomerController._(customerDao);
  }

  static CustomerController get instance => _instance!;

  Future<List<CustomerAccount>> getAccounts() => _dao.getAccounts();

  Future<Customer?> getCustomerById(int id) => _dao.getCustomerById(id);

  Future<double> getBalance(int customerId) => _dao.getBalance(customerId);

  Future<double> getTotalOutstanding() => _dao.getTotalOutstanding();

  Future<List<CustomerLedgerEntry>> getEntries(int customerId) =>
      _dao.getEntries(customerId);

  Future<Customer?> addCustomer(String name, String phone) async {
    final trimmedName = name.trim();
    final trimmedPhone = phone.trim();
    if (trimmedName.isEmpty) return null;
    final now = DateTimeStrategy.getCurrentTime();
    final id = await _dao.addCustomer(trimmedName, trimmedPhone, now);
    return Customer(id, trimmedName, trimmedPhone, createdAt: now);
  }

  Future<bool> updateCustomer(Customer customer) {
    customer.name = customer.name.trim();
    customer.phone = customer.phone.trim();
    return _dao.updateCustomer(customer);
  }

  /// Deletes a customer who has no ledger history.
  Future<bool> deleteCustomer(int customerId) async {
    if ((await _dao.getEntries(customerId)).isNotEmpty) return false;
    return _dao.deleteCustomer(customerId);
  }

  /// Adds [amount] to the customer's utang for the finished sale [saleId].
  Future<void> recordCharge({
    required int customerId,
    required int saleId,
    required double amount,
  }) async {
    if (amount <= 0) return;
    await _dao.addEntry(
      customerId: customerId,
      saleId: saleId,
      type: CustomerLedgerEntry.typeCharge,
      amount: amount,
      account: '',
      note: '',
      date: DateTimeStrategy.getCurrentTime(),
    );
  }

  /// Applies a payment against the customer's utang. Returns false when the
  /// amount is not positive or exceeds the outstanding balance.
  Future<bool> recordPayment({
    required int customerId,
    required double amount,
    required String account,
    String note = '',
  }) async {
    if (amount.isNaN || amount.isInfinite || amount <= 0) return false;
    final balance = await _dao.getBalance(customerId);
    if (amount > balance + 0.005) return false;
    await _dao.addEntry(
      customerId: customerId,
      saleId: -1,
      type: CustomerLedgerEntry.typePayment,
      amount: amount,
      account: account,
      note: note.trim(),
      date: DateTimeStrategy.getCurrentTime(),
    );
    final capital = CapitalController.instance;
    if (account == 'GCASH') {
      await capital.setGcashBalance(await capital.getGcashBalance() + amount);
    } else {
      await capital.setStoreCash(await capital.getStoreCash() + amount);
    }
    return true;
  }

  Future<CustomerLedgerEntry?> getChargeForSale(int saleId) =>
      _dao.getChargeBySaleId(saleId);

  Future<double> getBalanceAsOfEntry(int customerId, int entryId) =>
      _dao.getBalanceThroughEntry(customerId, entryId);

  /// Reverses part of the charge for [saleId] after the sale was voided or
  /// refunded. No money moves: the utang simply shrinks.
  Future<void> recordReturn({
    required int customerId,
    required int saleId,
    required double amount,
    String note = '',
  }) async {
    if (amount <= 0) return;
    await _dao.addEntry(
      customerId: customerId,
      saleId: saleId,
      type: CustomerLedgerEntry.typeReturn,
      amount: amount,
      account: '',
      note: note.trim(),
      date: DateTimeStrategy.getCurrentTime(),
    );
  }
}
