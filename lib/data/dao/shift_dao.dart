import '../../domain/shift/shift_models.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for shifts and the money totals that make up an X / Z reading.
abstract class ShiftDao {
  Future<Shift?> getOpenShift();
  Future<List<Shift>> getClosedShifts();
  Future<int> openShift({
    required String openedAt,
    required String openedBy,
    required double openingCash,
    required double registerAtOpen,
    required double gcashAtOpen,
  });
  Future<void> closeShift({
    required int id,
    required String closedAt,
    required String closedBy,
    required double countedCash,
    required double expectedCash,
    required double variance,
    required double gcashEnd,
    required double totalSales,
    required String notes,
    required String reportJson,
  });

  /// Money totals for the window [start, end] (both `yyyy-MM-dd HH:mm:ss`).
  Future<ShiftTotals> collectTotals({
    required String start,
    required String end,
  });
}

class ShiftDaoImpl implements ShiftDao {
  ShiftDaoImpl(this._database);

  final Database _database;

  static const _tShift = DatabaseContents.tableShift;

  Shift _fromRow(Map<String, Object?> row) {
    return Shift(
      id: asInt(row['_id']) ?? 0,
      status: asString(row['status']) ?? Shift.statusOpen,
      openedAt: asString(row['opened_at']) ?? '',
      openedBy: asString(row['opened_by']) ?? '',
      openingCash: asDouble(row['opening_cash']) ?? 0.0,
      registerAtOpen: asDouble(row['register_at_open']) ?? 0.0,
      gcashAtOpen: asDouble(row['gcash_at_open']) ?? 0.0,
      closedAt: asString(row['closed_at']),
      closedBy: asString(row['closed_by']) ?? '',
      countedCash: asDouble(row['counted_cash']),
      expectedCash: asDouble(row['expected_cash']),
      variance: asDouble(row['variance']),
      gcashEnd: asDouble(row['gcash_end']),
      totalSales: asDouble(row['total_sales']) ?? 0.0,
      notes: asString(row['notes']) ?? '',
      reportJson: asString(row['report_json']) ?? '',
    );
  }

  @override
  Future<Shift?> getOpenShift() async {
    final rows = await _database.select(
      "SELECT * FROM $_tShift WHERE status = '${Shift.statusOpen}' ORDER BY _id DESC LIMIT 1",
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  Future<List<Shift>> getClosedShifts() async {
    final rows = await _database.select(
      "SELECT * FROM $_tShift WHERE status = '${Shift.statusClosed}' ORDER BY closed_at DESC, _id DESC",
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<int> openShift({
    required String openedAt,
    required String openedBy,
    required double openingCash,
    required double registerAtOpen,
    required double gcashAtOpen,
  }) {
    return _database.insert(_tShift, {
      'status': Shift.statusOpen,
      'opened_at': openedAt,
      'opened_by': openedBy,
      'opening_cash': openingCash,
      'register_at_open': registerAtOpen,
      'gcash_at_open': gcashAtOpen,
    });
  }

  @override
  Future<void> closeShift({
    required int id,
    required String closedAt,
    required String closedBy,
    required double countedCash,
    required double expectedCash,
    required double variance,
    required double gcashEnd,
    required double totalSales,
    required String notes,
    required String reportJson,
  }) {
    return _database.update(_tShift, {
      '_id': id,
      'status': Shift.statusClosed,
      'closed_at': closedAt,
      'closed_by': closedBy,
      'counted_cash': countedCash,
      'expected_cash': expectedCash,
      'variance': variance,
      'gcash_end': gcashEnd,
      'total_sales': totalSales,
      'notes': notes,
      'report_json': reportJson,
    });
  }

  @override
  Future<ShiftTotals> collectTotals({
    required String start,
    required String end,
  }) async {
    final startDate = start.length >= 10 ? start.substring(0, 10) : start;
    final endDate = end.length >= 10 ? end.substring(0, 10) : end;

    final salesRows = await _database.select(
      'SELECT COUNT(*) AS cnt, '
      'COALESCE(SUM(COALESCE(paid_total, total)), 0) AS gross, '
      'COALESCE(SUM(COALESCE(discount, 0)), 0) AS disc, '
      "COALESCE(SUM(CASE WHEN payment = 'GCASH' THEN COALESCE(paid_total, total) ELSE 0 END), 0) AS gcash, "
      "COALESCE(SUM(CASE WHEN payment = 'UTANG' THEN COALESCE(paid_total, total) ELSE 0 END), 0) AS utang, "
      "COALESCE(SUM(CASE WHEN COALESCE(payment, 'CASH') NOT IN ('GCASH', 'UTANG') THEN COALESCE(paid_total, total) ELSE 0 END), 0) AS cash "
      "FROM ${DatabaseContents.tableSale} WHERE status = 'ENDED' "
      "AND end_time >= '$start' AND end_time <= '$end'",
    );
    final sales = salesRows.isEmpty
        ? const <String, Object?>{}
        : salesRows.first;

    final returnRows = await _database.select(
      'SELECT COUNT(*) AS cnt, '
      "COALESCE(SUM(CASE WHEN type = 'VOID' THEN 1 ELSE 0 END), 0) AS voids, "
      "COALESCE(SUM(CASE WHEN account = 'GCASH' THEN amount ELSE 0 END), 0) AS gcash, "
      "COALESCE(SUM(CASE WHEN account = 'UTANG' THEN amount ELSE 0 END), 0) AS utang, "
      "COALESCE(SUM(CASE WHEN account NOT IN ('GCASH', 'UTANG') THEN amount ELSE 0 END), 0) AS cash "
      'FROM ${DatabaseContents.tableSaleReturn} '
      "WHERE date >= '$start' AND date <= '$end'",
    );
    final returns = returnRows.isEmpty
        ? const <String, Object?>{}
        : returnRows.first;

    final collectionRows = await _database.select(
      "SELECT COALESCE(SUM(CASE WHEN account = 'GCASH' THEN amount ELSE 0 END), 0) AS gcash, "
      "COALESCE(SUM(CASE WHEN account != 'GCASH' THEN amount ELSE 0 END), 0) AS cash "
      'FROM ${DatabaseContents.tableCustomerLedger} '
      "WHERE type = 'PAYMENT' AND date >= '$start' AND date <= '$end'",
    );
    final collections = collectionRows.isEmpty
        ? const <String, Object?>{}
        : collectionRows.first;

    final loadingRows = await _database.select(
      "SELECT COALESCE(SUM(CASE WHEN payment_method = 'GCASH' THEN amount_sold ELSE 0 END), 0) AS gcash, "
      "COALESCE(SUM(CASE WHEN COALESCE(payment_method, 'CASH') != 'GCASH' THEN amount_sold ELSE 0 END), 0) AS cash "
      'FROM ${DatabaseContents.tableLoadingTransaction} '
      "WHERE type = 'SALE' AND date >= '$start' AND date <= '$end'",
    );
    final loading = loadingRows.isEmpty
        ? const <String, Object?>{}
        : loadingRows.first;

    // Finance rows carry a date only, so the whole opening..closing days count.
    final financeRows = await _database.select(
      'SELECT type, account, COUNT(*) AS cnt, COALESCE(SUM(amount), 0) AS total '
      'FROM ${DatabaseContents.tableFinanceTransaction} '
      "WHERE type IN ('EXPENSE', 'INCOME') "
      "AND date >= '$startDate' AND date <= '$endDate' "
      'GROUP BY type, account',
    );
    var cashExpenses = 0.0;
    var gcashExpenses = 0.0;
    var cashIncome = 0.0;
    var gcashIncome = 0.0;
    var expenseCount = 0;
    for (final row in financeRows) {
      final type = asString(row['type']) ?? '';
      final account = asString(row['account']) ?? 'CASH';
      final total = asDouble(row['total']) ?? 0.0;
      final count = asInt(row['cnt']) ?? 0;
      if (type == 'EXPENSE') {
        expenseCount += count;
        if (account == 'GCASH') {
          gcashExpenses += total;
        } else {
          cashExpenses += total;
        }
      } else if (type == 'INCOME') {
        if (account == 'GCASH') {
          gcashIncome += total;
        } else {
          cashIncome += total;
        }
      }
    }

    return ShiftTotals(
      salesCount: asInt(sales['cnt']) ?? 0,
      grossSales: asDouble(sales['gross']) ?? 0.0,
      discounts: asDouble(sales['disc']) ?? 0.0,
      cashSales: asDouble(sales['cash']) ?? 0.0,
      gcashSales: asDouble(sales['gcash']) ?? 0.0,
      utangSales: asDouble(sales['utang']) ?? 0.0,
      returnCount: asInt(returns['cnt']) ?? 0,
      voidCount: asInt(returns['voids']) ?? 0,
      cashRefunds: asDouble(returns['cash']) ?? 0.0,
      gcashRefunds: asDouble(returns['gcash']) ?? 0.0,
      utangRefunds: asDouble(returns['utang']) ?? 0.0,
      cashCollections: asDouble(collections['cash']) ?? 0.0,
      gcashCollections: asDouble(collections['gcash']) ?? 0.0,
      cashLoadingSales: asDouble(loading['cash']) ?? 0.0,
      gcashLoadingSales: asDouble(loading['gcash']) ?? 0.0,
      cashExpenses: cashExpenses,
      gcashExpenses: gcashExpenses,
      cashIncome: cashIncome,
      gcashIncome: gcashIncome,
      expenseCount: expenseCount,
    );
  }
}
