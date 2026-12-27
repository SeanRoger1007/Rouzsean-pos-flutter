import '../../domain/loading/loading_models.dart';
import '../database.dart';
import '../database_contents.dart';

/// DAO for the Loading Station (port of `LoadingDao` / `LoadingDaoAndroid`).
abstract class LoadingDao {
  Future<List<LoadingCategory>> getAllCategories();
  Future<int> addCategory(String name);
  Future<bool> deleteCategory(int id);
  Future<void> updateBalance(int catId, double newBalance);

  Future<List<LoadingSubCategory>> getSubCategories(int catId);
  Future<int> addSubCategory(int catId, String name, double cost, double price);
  Future<bool> deleteSubCategory(int id);

  Future<void> addTransaction(LoadingTransaction transaction);
  Future<List<LoadingTransaction>> getTransactions(
    String type,
    String startDate,
    String endDate,
  );
}

class LoadingDaoImpl implements LoadingDao {
  LoadingDaoImpl(this._database);

  final Database _database;

  static const _tCategory = DatabaseContents.tableLoadingCategory;
  static const _tSubCategory = DatabaseContents.tableLoadingSubCategory;
  static const _tTransaction = DatabaseContents.tableLoadingTransaction;

  @override
  Future<List<LoadingCategory>> getAllCategories() async {
    final rows = await _database.select(
      'SELECT * FROM $_tCategory ORDER BY name',
    );
    return rows
        .map(
          (row) => LoadingCategory(
            asInt(row['_id']) ?? 0,
            asString(row['name']) ?? '',
            asDouble(row['balance']) ?? 0.0,
          ),
        )
        .toList();
  }

  @override
  Future<int> addCategory(String name) {
    return _database.insert(_tCategory, {'name': name, 'balance': 0.0});
  }

  @override
  Future<bool> deleteCategory(int id) async {
    await _database.execute('DELETE FROM $_tSubCategory WHERE cat_id = $id');
    await _database.execute('DELETE FROM $_tTransaction WHERE cat_id = $id');
    return _database.delete(_tCategory, id);
  }

  @override
  Future<void> updateBalance(int catId, double newBalance) async {
    await _database.update(_tCategory, {'_id': catId, 'balance': newBalance});
  }

  @override
  Future<List<LoadingSubCategory>> getSubCategories(int catId) async {
    final rows = await _database.select(
      'SELECT * FROM $_tSubCategory WHERE cat_id = $catId',
    );
    return rows
        .map(
          (row) => LoadingSubCategory(
            asInt(row['_id']) ?? 0,
            asInt(row['cat_id']) ?? catId,
            asString(row['name']) ?? '',
            asDouble(row['cost']) ?? 0.0,
            asDouble(row['price']) ?? 0.0,
          ),
        )
        .toList();
  }

  @override
  Future<int> addSubCategory(
    int catId,
    String name,
    double cost,
    double price,
  ) {
    return _database.insert(_tSubCategory, {
      'cat_id': catId,
      'name': name,
      'cost': cost,
      'price': price,
    });
  }

  @override
  Future<bool> deleteSubCategory(int id) => _database.delete(_tSubCategory, id);

  @override
  Future<void> addTransaction(LoadingTransaction t) async {
    await _database.insert(_tTransaction, {
      'cat_id': t.categoryId,
      'subcat_id': t.subCategoryId,
      'type': t.type,
      'amount_deducted': t.amountDeducted,
      'amount_sold': t.amountSold,
      'amount_paid': t.amountPaid,
      'date': t.date,
      'payment_method': t.paymentMethod,
    });
  }

  @override
  Future<List<LoadingTransaction>> getTransactions(
    String type,
    String startDate,
    String endDate,
  ) async {
    final rows = await _database.select(
      "SELECT * FROM $_tTransaction WHERE type = '$type' AND date BETWEEN "
      "'$startDate 00:00:00' AND '$endDate 23:59:59'",
    );
    return rows
        .map(
          (row) => LoadingTransaction(
            asInt(row['_id']) ?? 0,
            asInt(row['cat_id']) ?? -1,
            asInt(row['subcat_id']) ?? -1,
            asString(row['type']) ?? '',
            asDouble(row['amount_deducted']) ?? 0.0,
            asDouble(row['amount_sold']) ?? 0.0,
            asDouble(row['amount_paid']) ?? 0.0,
            asString(row['date']) ?? '',
            asString(row['payment_method']) ?? 'CASH',
          ),
        )
        .toList();
  }
}
