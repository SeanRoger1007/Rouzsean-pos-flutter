import '../../data/database.dart';
import '../../data/database_contents.dart';
import '../capital/capital_controller.dart';
import 'finance_category.dart';
import 'finance_transaction.dart';

/// Finance categories and transactions (port of `FinanceController`).
///
/// Adding a transaction also adjusts the Cash Register / GCash balance.
class FinanceController {
  FinanceController._(this._db);

  static FinanceController? _instance;

  final Database _db;

  static void init(Database database) {
    _instance = FinanceController._(database);
  }

  static FinanceController get instance => _instance!;

  Future<List<FinanceCategory>> getCategories(String type) async {
    final rows = await _db.select(
      'SELECT * FROM ${DatabaseContents.tableFinanceCategory} WHERE type = \'$type\'',
    );
    final list = <FinanceCategory>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      if (id == null) continue;
      list.add(
        FinanceCategory(
          id,
          asString(row['name']) ?? '',
          asString(row['type']) ?? '',
        ),
      );
    }
    return list;
  }

  Future<void> addCategory(String name, String type) async {
    await _db.insert(DatabaseContents.tableFinanceCategory, {
      'name': name,
      'type': type,
    });
  }

  Future<void> deleteCategory(int categoryId) async {
    // Transactions are kept in history; their category name falls back to
    // 'Deleted Category' through the LEFT JOIN in getTransactionsBetween.
    await _db.delete(DatabaseContents.tableFinanceCategory, categoryId);
  }

  Future<int> findOrCreateCategory(String name, String type) async {
    var categories = await getCategories(type);
    for (final cat in categories) {
      if (cat.name.toLowerCase() == name.toLowerCase()) return cat.id;
    }
    await addCategory(name, type);
    categories = await getCategories(type);
    for (final cat in categories) {
      if (cat.name.toLowerCase() == name.toLowerCase()) return cat.id;
    }
    return -1;
  }

  Future<void> addTransaction(
    int categoryId,
    double amount,
    String date,
    String account,
    String notes,
    String type,
  ) async {
    await _db.insert(DatabaseContents.tableFinanceTransaction, {
      'category_id': categoryId,
      'amount': amount,
      'date': date,
      'account': account,
      'notes': notes,
      'type': type,
    });

    // Update balances
    final capital = CapitalController.instance;
    if (type == 'EXPENSE') {
      if (account == 'CASH') {
        await capital.setStoreCash(await capital.getStoreCash() - amount);
      } else {
        await capital.setGcashBalance(await capital.getGcashBalance() - amount);
      }
    } else {
      if (account == 'CASH') {
        await capital.setStoreCash(await capital.getStoreCash() + amount);
      } else {
        await capital.setGcashBalance(await capital.getGcashBalance() + amount);
      }
    }
  }

  Future<double> getTotalAmountBetween(
    String type,
    String? account,
    String startDate,
    String endDate,
  ) async {
    final query = StringBuffer()
      ..write(
        'SELECT SUM(t.amount) as total FROM ${DatabaseContents.tableFinanceTransaction} t ',
      )
      ..write('WHERE t.type = \'$type\' ');
    if (account != null) {
      query.write('AND t.account = \'$account\' ');
    }
    query.write(
      'AND t.date >= \'$startDate\' AND t.date <= \'$endDate 23:59:59\'',
    );
    final rows = await _db.select(query.toString());
    if (rows.isNotEmpty) {
      return asDouble(rows.first['total']) ?? 0;
    }
    return 0;
  }

  Future<List<FinanceTransaction>> getTransactionsBetween(
    String type,
    String start,
    String end,
  ) async {
    // Use >= and <= to handle both date-only and date-time strings correctly
    final rows = await _db.select(
      'SELECT t.*, COALESCE(c.name, \'Deleted Category\') as category_name '
      'FROM ${DatabaseContents.tableFinanceTransaction} t '
      'LEFT JOIN ${DatabaseContents.tableFinanceCategory} c ON t.category_id = c._id '
      'WHERE t.type = \'$type\' AND t.date >= \'$start\' AND t.date <= \'$end 23:59:59\'',
    );
    final list = <FinanceTransaction>[];
    for (final row in rows) {
      final id = asInt(row['_id']);
      final catId = asInt(row['category_id']);
      if (id == null || catId == null) continue;
      list.add(
        FinanceTransaction(
          id,
          catId,
          asDouble(row['amount']) ?? 0.0,
          asString(row['date']) ?? '',
          asString(row['account']) ?? '',
          asString(row['notes']) ?? '',
          asString(row['category_name']) ?? '',
        ),
      );
    }
    return list;
  }
}
