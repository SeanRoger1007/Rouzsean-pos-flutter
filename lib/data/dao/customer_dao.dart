import '../../domain/utang/customer.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for customer utang (credit) accounts and their ledger entries.
abstract class CustomerDao {
  /// Every customer with their current balance, customers who owe money first.
  Future<List<CustomerAccount>> getAccounts();
  Future<Customer?> getCustomerById(int id);
  Future<int> addCustomer(String name, String phone, String createdAt);
  Future<bool> updateCustomer(Customer customer);
  Future<bool> deleteCustomer(int id);

  Future<int> addEntry({
    required int customerId,
    required int saleId,
    required String type,
    required double amount,
    required String account,
    required String note,
    required String date,
  });

  /// Entries of one customer, newest first.
  Future<List<CustomerLedgerEntry>> getEntries(int customerId);
  Future<CustomerLedgerEntry?> getChargeBySaleId(int saleId);
  Future<double> getBalance(int customerId);

  /// Balance right after the entry with [entryId] was written.
  Future<double> getBalanceThroughEntry(int customerId, int entryId);
  Future<double> getTotalOutstanding();
}

class CustomerDaoImpl implements CustomerDao {
  CustomerDaoImpl(this._database);

  final Database _database;

  static const _tCustomer = DatabaseContents.tableCustomer;
  static const _tLedger = DatabaseContents.tableCustomerLedger;

  static const _signedAmount =
      "CASE WHEN type IN ('PAYMENT', 'RETURN') THEN -amount ELSE amount END";

  @override
  Future<List<CustomerAccount>> getAccounts() async {
    final rows = await _database.select(
      'SELECT c.*, COALESCE((SELECT SUM($_signedAmount) FROM $_tLedger l '
      'WHERE l.customer_id = c._id), 0) AS balance '
      'FROM $_tCustomer c ORDER BY c.name COLLATE NOCASE ASC',
    );
    final list = <CustomerAccount>[];
    for (final row in rows) {
      final customer = _customerFromRow(row);
      if (customer == null) continue;
      list.add(CustomerAccount(customer, asDouble(row['balance']) ?? 0.0));
    }
    list.sort((a, b) {
      final aOwes = a.hasBalance ? 0 : 1;
      final bOwes = b.hasBalance ? 0 : 1;
      if (aOwes != bOwes) return aOwes.compareTo(bOwes);
      if (aOwes == 0 && (a.balance - b.balance).abs() > 0.005) {
        return b.balance.compareTo(a.balance);
      }
      return a.customer.name.toLowerCase().compareTo(
        b.customer.name.toLowerCase(),
      );
    });
    return list;
  }

  @override
  Future<Customer?> getCustomerById(int id) async {
    final rows = await _database.select(
      'SELECT * FROM $_tCustomer WHERE _id = $id',
    );
    if (rows.isEmpty) return null;
    return _customerFromRow(rows.first);
  }

  @override
  Future<int> addCustomer(String name, String phone, String createdAt) {
    return _database.insert(_tCustomer, {
      'name': name,
      'phone': phone,
      'created_at': createdAt,
    });
  }

  @override
  Future<bool> updateCustomer(Customer customer) {
    return _database.update(_tCustomer, {
      '_id': customer.id,
      'name': customer.name,
      'phone': customer.phone,
      'created_at': customer.createdAt,
    });
  }

  @override
  Future<bool> deleteCustomer(int id) => _database.delete(_tCustomer, id);

  @override
  Future<int> addEntry({
    required int customerId,
    required int saleId,
    required String type,
    required double amount,
    required String account,
    required String note,
    required String date,
  }) {
    return _database.insert(_tLedger, {
      'customer_id': customerId,
      'sale_id': saleId,
      'type': type,
      'amount': amount,
      'account': account,
      'note': note,
      'date': date,
    });
  }

  @override
  Future<List<CustomerLedgerEntry>> getEntries(int customerId) async {
    final rows = await _database.select(
      'SELECT * FROM $_tLedger WHERE customer_id = $customerId '
      'ORDER BY date DESC, _id DESC',
    );
    final list = <CustomerLedgerEntry>[];
    for (final row in rows) {
      final entry = _entryFromRow(row);
      if (entry != null) list.add(entry);
    }
    return list;
  }

  @override
  Future<CustomerLedgerEntry?> getChargeBySaleId(int saleId) async {
    final rows = await _database.select(
      "SELECT * FROM $_tLedger WHERE sale_id = $saleId AND type = 'CHARGE' "
      'ORDER BY _id ASC LIMIT 1',
    );
    if (rows.isEmpty) return null;
    return _entryFromRow(rows.first);
  }

  @override
  Future<double> getBalance(int customerId) async {
    final rows = await _database.select(
      'SELECT COALESCE(SUM($_signedAmount), 0) AS balance FROM $_tLedger '
      'WHERE customer_id = $customerId',
    );
    return _sumOf(rows);
  }

  @override
  Future<double> getBalanceThroughEntry(int customerId, int entryId) async {
    final rows = await _database.select(
      'SELECT COALESCE(SUM($_signedAmount), 0) AS balance FROM $_tLedger '
      'WHERE customer_id = $customerId AND _id <= $entryId',
    );
    return _sumOf(rows);
  }

  @override
  Future<double> getTotalOutstanding() async {
    final rows = await _database.select(
      'SELECT COALESCE(SUM(CASE WHEN b.balance > 0 THEN b.balance ELSE 0 END), 0) AS total '
      'FROM (SELECT customer_id, SUM($_signedAmount) AS balance FROM $_tLedger '
      'GROUP BY customer_id) b',
    );
    return _sumOf(rows, column: 'total');
  }

  double _sumOf(List<Map<String, Object?>> rows, {String column = 'balance'}) {
    if (rows.isEmpty) return 0.0;
    return asDouble(rows.first[column]) ?? 0.0;
  }

  Customer? _customerFromRow(Map<String, Object?> row) {
    final id = asInt(row['_id']);
    if (id == null) return null;
    return Customer(
      id,
      asString(row['name']) ?? '',
      asString(row['phone']) ?? '',
      createdAt: asString(row['created_at']) ?? '',
    );
  }

  CustomerLedgerEntry? _entryFromRow(Map<String, Object?> row) {
    final id = asInt(row['_id']);
    final customerId = asInt(row['customer_id']);
    if (id == null || customerId == null) return null;
    return CustomerLedgerEntry(
      id,
      customerId,
      asString(row['type']) ?? '',
      asDouble(row['amount']) ?? 0.0,
      asString(row['date']) ?? '',
      saleId: asInt(row['sale_id']) ?? -1,
      account: asString(row['account']) ?? '',
      note: asString(row['note']) ?? '',
    );
  }
}
